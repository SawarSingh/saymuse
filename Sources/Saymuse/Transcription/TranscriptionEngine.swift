import Foundation

/// Anything that turns 16 kHz mono audio into text.
///
/// Saymuse ships with an on-device engine (`WhisperKitEngine`). A cloud speech-to-text
/// provider can be added later by conforming a new type to this protocol and returning it
/// from `TranscriptionEngines.make(for:)` – the dictation pipeline doesn't care where text comes from.
protocol TranscriptionEngine: AnyObject, Sendable {
    var displayName: String { get }
    /// Download/load whatever the engine needs. Safe to call more than once.
    func prepare(onEvent: @escaping @Sendable (PrepareEvent) -> Void) async throws
    /// `vocabulary` lists names and terms the user wants spelled their way; engines may use it
    /// to bias recognition (Whisper takes it as a prompt).
    func transcribe(_ samples: [Float], vocabulary: [String]) async throws -> String
}

enum PrepareEvent: Sendable {
    case downloading(Double)
    case loading
}

enum TranscriptionEngines {
    static func make(modelID: String) -> any TranscriptionEngine {
        // Future: switch on a "provider" preference (e.g. .cloud) here.
        WhisperKitEngine(variant: modelID)
    }
}

/// Small on-device fixes applied to every transcript, with or without the Claude cleanup pass.
enum TranscriptPostProcessor {
    static func basic(_ text: String) -> String {
        var t = text
        // Whisper emits markers like [BLANK_AUDIO], (music) or [inaudible] for non-speech.
        t = t.replacingOccurrences(of: #"\[[^\]]*\]|\((?:music|applause|silence|inaudible|laughs?|sighs?)\)"#,
                                   with: "", options: [.regularExpression, .caseInsensitive])
        t = t.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        return t
    }

    /// Whisper tends to "hear" these on near-silent clips.
    static func isLikelyHallucination(_ text: String) -> Bool {
        let normalized = text.lowercased().trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
        return ["", "you", "thank you", "thanks for watching", "thank you for watching", "bye"].contains(normalized)
    }
}
