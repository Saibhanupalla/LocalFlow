import SwiftUI

struct SettingsView: View {
    @AppStorage("whisperModel") private var whisperModel = AppSettings.defaultWhisperModel
    @AppStorage("ollamaModel") private var ollamaModel = "qwen2.5:3b"
    @AppStorage("ollamaBaseURL") private var ollamaBaseURL = "http://127.0.0.1:11434"
    @AppStorage("cleanupEnabled") private var cleanupEnabled = true
    @AppStorage("soundsEnabled") private var soundsEnabled = true

    /// Called when the Whisper model selection changes so the app can reload it.
    var onWhisperModelChange: (String) -> Void

    var body: some View {
        Form {
            Section("Speech to text (on-device)") {
                Picker("Whisper model", selection: $whisperModel) {
                    ForEach(AppSettings.whisperModelOptions, id: \.self) { Text($0) }
                }
                Text("Changing the model triggers a download on first use (tiny ≈ 75 MB, 626MB turbo ≈ 626 MB).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Cleanup (Ollama)") {
                Toggle("Polish transcript with local LLM", isOn: $cleanupEnabled)
                TextField("Ollama model", text: $ollamaModel)
                TextField("Ollama URL", text: $ollamaBaseURL)
                Text("Pull the model first: `ollama pull \(ollamaModel)`. If Ollama is unreachable, the raw transcript is inserted instead.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("General") {
                Toggle("Sound effects", isOn: $soundsEnabled)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 380)
        .onChange(of: whisperModel) { _, newValue in
            onWhisperModelChange(newValue)
        }
    }
}
