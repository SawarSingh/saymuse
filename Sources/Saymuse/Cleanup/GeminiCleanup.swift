import Foundation

/// Cleanup with Google's Gemini API: sends only the transcript text, like the Claude engine.
/// The free tier is enough for dictation. Any failure falls back to the uncleaned transcript.
enum GeminiCleanup {
    static let defaultModel = "gemini-3.5-flash-lite"
    private static let endpointBase = "https://generativelanguage.googleapis.com/v1beta/models"

    static func clean(
        _ transcript: String,
        apiKey: String,
        model: String = defaultModel,
        context: CleanupService.Context = CleanupService.Context()
    ) async throws -> String {
        var request = URLRequest(url: modelURL(model), timeoutInterval: 25)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: requestBody(transcript, context: context))

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw GeminiError.badResponse }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let text = try parseResponse(status: http.statusCode, json: json)
        return try OllamaCleanup.sanitize(text, original: transcript, allowedWords: context.vocabulary)
    }

    /// The Gemini form of the shared cleanup prompt. Temperature is fixed at 0 and thinking is
    /// kept to a minimum so dictation stays fast.
    static func requestBody(_ transcript: String, context: CleanupService.Context) -> [String: Any] {
        [
            "systemInstruction": ["parts": [["text": CleanupService.systemPrompt]]],
            "contents": [
                ["role": "user", "parts": [["text": CleanupService.userMessage(transcript, context)]]],
            ],
            "generationConfig": [
                "temperature": 0,
                "maxOutputTokens": 8192,
                "thinkingConfig": ["thinkingLevel": "MINIMAL"],
            ],
        ]
    }

    /// Keeps the model name safe for a URL path, falling back to the default.
    static func modelURL(_ model: String) -> URL {
        let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-")
        let safe = !trimmed.isEmpty && trimmed.unicodeScalars.allSatisfy(allowed.contains) ? trimmed : defaultModel
        return URL(string: "\(endpointBase)/\(safe):generateContent")!
    }

    static func parseResponse(status: Int, json: [String: Any]?) throws -> String {
        guard status == 200, let json else {
            let message = ((json?["error"] as? [String: Any])?["message"] as? String) ?? "HTTP \(status)"
            throw GeminiError.api(status: status, message: message)
        }
        if (json["promptFeedback"] as? [String: Any])?["blockReason"] as? String != nil {
            throw GeminiError.noCleanup
        }
        guard let candidate = (json["candidates"] as? [[String: Any]])?.first else { throw GeminiError.noCleanup }
        if let reason = candidate["finishReason"] as? String {
            if ["SAFETY", "RECITATION", "BLOCKLIST", "PROHIBITED_CONTENT", "SPII", "OTHER"].contains(reason) {
                throw GeminiError.noCleanup
            }
        }
        let parts = (candidate["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? []
        let text = parts
            .compactMap { $0["text"] as? String }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw GeminiError.noCleanup }
        return text
    }

    enum GeminiError: LocalizedError {
        case badResponse, noCleanup
        case api(status: Int, message: String)

        var errorDescription: String? {
            switch self {
            case .badResponse: "No response from the Gemini API."
            case .noCleanup: "Gemini returned no cleanup, so the transcript was typed as spoken."
            case .api(let status, let message):
                switch status {
                case 400, 403: "That Gemini API key was rejected."
                case 429: "Gemini's free limit was reached, so the transcript was typed as spoken."
                default: "Gemini API error: \(message)"
                }
            }
        }
    }
}
