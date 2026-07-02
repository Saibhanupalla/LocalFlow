import Foundation

/// Client for a local Ollama server used as the transcript cleanup pass.
enum OllamaClient {
    enum OllamaError: LocalizedError {
        case badResponse
        case emptyOutput
        var errorDescription: String? {
            switch self {
            case .badResponse: return "Ollama returned an error"
            case .emptyOutput: return "Ollama returned empty output"
            }
        }
    }

    static let cleanupTimeout: TimeInterval = 12

    static let systemPrompt = """
    You clean up raw speech-to-text transcripts from a dictation app. Rewrite the transcript with:
    - Correct punctuation, capitalization, and paragraph breaks
    - Filler words removed (um, uh, you know, like when used as filler)
    - Self-corrections resolved: when the speaker changes their mind ("at 5pm... actually, 6pm"), keep only the final version
    - Numbered or bulleted lists when the speaker clearly dictates a list

    Do NOT rephrase, summarize, translate, answer questions, or add any content. Preserve the speaker's wording, tone, and meaning. Output ONLY the cleaned text — no commentary, no surrounding quotes, no preamble.
    """

    private static var baseURL: URL {
        URL(string: AppSettings.ollamaBaseURL) ?? URL(string: "http://127.0.0.1:11434")!
    }

    static func isRunning() async -> Bool {
        var request = URLRequest(url: baseURL)
        request.timeoutInterval = 1.5
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            return (response as? HTTPURLResponse)?.statusCode == 200
        } catch {
            return false
        }
    }

    /// Starts `ollama serve` in the background if the binary is present.
    static func tryAutoLaunch() {
        let candidates = ["/opt/homebrew/bin/ollama", "/usr/local/bin/ollama", "/usr/bin/ollama"]
        guard let path = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = ["serve"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
    }

    /// Sends the raw transcript for cleanup. Throws on failure/timeout so the
    /// caller can fall back to inserting the raw transcript.
    static func cleanup(_ transcript: String) async throws -> String {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/chat"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = cleanupTimeout

        let body: [String: Any] = [
            "model": AppSettings.ollamaModel,
            "stream": false,
            "options": ["temperature": 0],
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": transcript],
            ],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw OllamaError.badResponse
        }

        struct ChatResponse: Decodable {
            struct Message: Decodable { let content: String }
            let message: Message
        }
        let decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        let cleaned = postProcess(decoded.message.content)
        guard !cleaned.isEmpty else { throw OllamaError.emptyOutput }
        return cleaned
    }

    /// Strips reasoning blocks (some models emit <think>...</think>) and
    /// accidental wrapping quotes.
    private static func postProcess(_ raw: String) -> String {
        var text = raw
        if let regex = try? NSRegularExpression(pattern: "<think>[\\s\\S]*?</think>", options: []) {
            text = regex.stringByReplacingMatches(
                in: text,
                range: NSRange(text.startIndex..., in: text),
                withTemplate: ""
            )
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.count >= 2, text.hasPrefix("\""), text.hasSuffix("\"") {
            text = String(text.dropFirst().dropLast())
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
