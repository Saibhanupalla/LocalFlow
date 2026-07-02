import AppKit
import Foundation

/// Orchestrates one "dictation turn":
/// fn down → record; fn up → transcribe → Ollama cleanup → insert.
@MainActor
final class DictationController {
    enum State {
        case idle
        case recording
        case processing
    }

    private(set) var state: State = .idle {
        didSet { onStateChange?() }
    }

    /// Menu bar toggle.
    var enabled = true
    /// Set by AppDelegate once the Whisper model finished loading.
    var modelReady = false

    var onStateChange: (() -> Void)?

    private let transcriber: Transcriber
    private let hud: HUDController
    private let recorder = AudioRecorder()

    private var targetApp: NSRunningApplication?
    private var startedAt = Date()
    private var maxDurationTimer: Timer?

    private static let maxTurnDuration: TimeInterval = 60
    private static let minTurnDuration: TimeInterval = 0.35
    private static let silenceRMSThreshold: Float = 0.004

    init(transcriber: Transcriber, hud: HUDController) {
        self.transcriber = transcriber
        self.hud = hud
        recorder.levelHandler = { [weak self] level in
            self?.hud.model.push(level: level)
        }
    }

    // MARK: Hotkey entry points

    func fnDown() {
        guard enabled, state == .idle else { return }
        guard Permissions.microphoneGranted else {
            hud.showMessage("Microphone permission needed", success: false)
            Permissions.requestMicrophone { _ in }
            return
        }
        guard modelReady else {
            hud.showMessage("Speech model still loading…", success: false)
            return
        }
        startRecording()
    }

    func fnUp() {
        guard state == .recording else { return }
        finishRecording()
    }

    func escapePressed() {
        guard state == .recording else { return }
        cancelRecording()
    }

    // MARK: Turn lifecycle

    private func startRecording() {
        targetApp = NSWorkspace.shared.frontmostApplication
        do {
            try recorder.start()
        } catch {
            hud.showMessage("Mic error: \(error.localizedDescription)", success: false)
            return
        }
        startedAt = Date()
        state = .recording
        hud.showRecording()
        playSound("Pop")

        maxDurationTimer?.invalidate()
        maxDurationTimer = Timer.scheduledTimer(
            withTimeInterval: Self.maxTurnDuration,
            repeats: false
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.state == .recording else { return }
                self.finishRecording()
            }
        }
    }

    private func cancelRecording() {
        maxDurationTimer?.invalidate()
        _ = recorder.stop()
        state = .idle
        hud.showMessage("Cancelled", success: false, duration: 0.8)
    }

    private func finishRecording() {
        maxDurationTimer?.invalidate()
        let samples = recorder.stop()
        let duration = Date().timeIntervalSince(startedAt)

        // Ignore accidental fn taps and pure silence.
        guard duration >= Self.minTurnDuration, samples.count > 3200 else {
            state = .idle
            hud.hide()
            return
        }
        guard recorder.peakRMS >= Self.silenceRMSThreshold else {
            state = .idle
            hud.showMessage("No speech detected", success: false)
            return
        }

        state = .processing
        hud.showProcessing()
        let target = targetApp

        Task { [weak self] in
            guard let self else { return }
            defer { self.state = .idle }
            do {
                let raw = try await self.transcriber.transcribe(samples: samples)
                guard !raw.isEmpty else {
                    self.hud.showMessage("No speech detected", success: false)
                    return
                }

                var text = raw
                var usedFallback = false
                if AppSettings.cleanupEnabled {
                    do {
                        text = try await OllamaClient.cleanup(raw)
                    } catch {
                        usedFallback = true
                    }
                }

                let result = TextInserter.insert(text, targetApp: target)
                switch result {
                case .pasted:
                    self.playSound("Glass")
                    if usedFallback {
                        self.hud.showMessage("Inserted (raw — Ollama unavailable)", success: true)
                    } else {
                        self.hud.hide()
                    }
                case .clipboardOnly:
                    self.playSound("Glass")
                    self.hud.showMessage("Copied to clipboard (focus changed)", success: true, duration: 2.5)
                }
            } catch {
                self.playSound("Basso")
                self.hud.showMessage("Error: \(error.localizedDescription)", success: false, duration: 3)
            }
        }
    }

    private func playSound(_ name: String) {
        guard AppSettings.soundsEnabled else { return }
        NSSound(named: name)?.play()
    }
}
