import AVFoundation
import Foundation

/// Captures microphone audio and accumulates 16 kHz mono Float32 samples
/// (the format Whisper expects). Reports an RMS level for the HUD waveform.
final class AudioRecorder {
    /// Called on the main actor with a 0...1 level while recording.
    var levelHandler: (@MainActor (Float) -> Void)?

    /// Peak RMS observed during the current recording (silence detection).
    private(set) var peakRMS: Float = 0

    private let engine = AVAudioEngine()
    private var converter: AVAudioConverter?
    private var samples: [Float] = []
    private let sampleQueue = DispatchQueue(label: "localflow.audio.samples")

    private let targetFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32,
        sampleRate: 16000,
        channels: 1,
        interleaved: false
    )!

    enum RecorderError: LocalizedError {
        case noInput
        var errorDescription: String? { "No microphone input available" }
    }

    func start() throws {
        sampleQueue.sync { samples.removeAll() }
        peakRMS = 0

        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.channelCount > 0, inputFormat.sampleRate > 0 else {
            throw RecorderError.noInput
        }
        converter = AVAudioConverter(from: inputFormat, to: targetFormat)

        input.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { [weak self] buffer, _ in
            self?.process(buffer)
        }
        engine.prepare()
        try engine.start()
    }

    /// Stops the engine and returns all captured 16 kHz samples.
    func stop() -> [Float] {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        converter = nil
        return sampleQueue.sync { samples }
    }

    private func process(_ buffer: AVAudioPCMBuffer) {
        // Level metering from the raw input buffer.
        if let ch = buffer.floatChannelData, buffer.frameLength > 0 {
            let n = Int(buffer.frameLength)
            var sum: Float = 0
            let ptr = ch[0]
            for i in 0..<n { sum += ptr[i] * ptr[i] }
            let rms = (sum / Float(n)).squareRoot()
            if rms > peakRMS { peakRMS = rms }
            let level = min(1, rms * 12)
            DispatchQueue.main.async { [levelHandler] in
                MainActor.assumeIsolated { levelHandler?(level) }
            }
        }

        // Convert to 16 kHz mono.
        guard let converter else { return }
        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 16
        guard let out = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { return }

        var fed = false
        var convError: NSError?
        converter.convert(to: out, error: &convError) { _, status in
            if fed {
                status.pointee = .noDataNow
                return nil
            }
            fed = true
            status.pointee = .haveData
            return buffer
        }
        guard convError == nil, out.frameLength > 0, let outData = out.floatChannelData else { return }

        let chunk = Array(UnsafeBufferPointer(start: outData[0], count: Int(out.frameLength)))
        sampleQueue.async { [weak self] in
            self?.samples.append(contentsOf: chunk)
        }
    }
}
