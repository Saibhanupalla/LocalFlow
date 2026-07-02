import Foundation
import WhisperKit

/// On-device speech-to-text via WhisperKit (CoreML / Apple Neural Engine).
actor Transcriber {
    enum TranscriberError: LocalizedError {
        case notLoaded
        var errorDescription: String? { "Speech model is not loaded yet" }
    }

    private var whisperKit: WhisperKit?
    private var loadedModel: String?

    private var modelsFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LocalFlow/Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    var isReady: Bool { whisperKit != nil }

    /// Loads (downloading on first use) the given WhisperKit model variant.
    /// No-op when the requested model is already loaded.
    func ensureLoaded(model: String) async throws {
        if loadedModel == model, whisperKit != nil { return }
        whisperKit = nil
        loadedModel = nil

        let config = WhisperKitConfig(
            model: model,
            downloadBase: modelsFolder,
            verbose: false,
            logLevel: .error,
            prewarm: false,
            load: true,
            download: true
        )
        whisperKit = try await WhisperKit(config)
        loadedModel = model
    }

    /// Transcribes 16 kHz mono Float32 samples and returns plain text.
    func transcribe(samples: [Float]) async throws -> String {
        guard let whisperKit else { throw TranscriberError.notLoaded }

        var options = DecodingOptions()
        options.task = .transcribe
        options.temperature = 0
        options.skipSpecialTokens = true
        options.withoutTimestamps = true

        let results = try await whisperKit.transcribe(audioArray: samples, decodeOptions: options)
        let text = results
            .map { $0.text }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return Self.filterHallucinations(text)
    }

    /// Whisper emits marker strings like "[BLANK_AUDIO]" or "(silence)" on
    /// empty audio; treat a transcript that is only such markers as empty.
    private static func filterHallucinations(_ text: String) -> String {
        let stripped = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !stripped.isEmpty else { return "" }
        let isOnlyMarker = stripped.range(
            of: #"^[\[\(][^\]\)]*[\]\)]$"#,
            options: .regularExpression
        ) != nil
        return isOnlyMarker ? "" : stripped
    }
}
