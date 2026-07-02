import Foundation

/// UserDefaults-backed settings. Keys match the @AppStorage keys in SettingsView.
enum AppSettings {
    static let defaultWhisperModel = "large-v3-v20240930_626MB"
    static let whisperModelOptions = [
        "tiny",
        "base",
        "small",
        "large-v3-v20240930_626MB",
        "large-v3-v20240930_turbo",
    ]

    private static var d: UserDefaults { .standard }

    static var whisperModel: String {
        d.string(forKey: "whisperModel") ?? defaultWhisperModel
    }

    static var ollamaModel: String {
        d.string(forKey: "ollamaModel") ?? "qwen2.5:3b"
    }

    static var ollamaBaseURL: String {
        d.string(forKey: "ollamaBaseURL") ?? "http://127.0.0.1:11434"
    }

    static var cleanupEnabled: Bool {
        d.object(forKey: "cleanupEnabled") == nil ? true : d.bool(forKey: "cleanupEnabled")
    }

    static var soundsEnabled: Bool {
        d.object(forKey: "soundsEnabled") == nil ? true : d.bool(forKey: "soundsEnabled")
    }
}
