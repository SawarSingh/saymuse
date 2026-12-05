import Foundation
import WhisperKit

/// On-device transcription with WhisperKit (Core ML Whisper models from Hugging Face).
/// The model downloads to ~/Library/Application Support/Saymuse/Models on first use, then works offline.
final actor WhisperKitEngine: TranscriptionEngine {
    nonisolated let variant: String
    nonisolated var displayName: String { WhisperModelOption.named(variant).name }

    private var kit: WhisperKit?
    private static let repo = "argmaxinc/whisperkit-coreml"

    init(variant: String) {
        self.variant = variant
    }

    /// Folder of an already-downloaded model, if any (lets launches work offline).
    nonisolated static func localFolder(for variant: String) -> URL? {
        let root = AppPaths.models.appendingPathComponent("models/\(repo)", isDirectory: true)
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: root.path) else { return nil }
        let match = names.first { $0 == "openai_whisper-\(variant)" } ?? names.first { $0.hasSuffix("-\(variant)") }
        guard let match else { return nil }
        let folder = root.appendingPathComponent(match, isDirectory: true)
        let needed = ["AudioEncoder.mlmodelc", "TextDecoder.mlmodelc", "MelSpectrogram.mlmodelc"]
        let complete = needed.allSatisfy { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) }
        return complete ? folder : nil
    }

    nonisolated static func isDownloaded(_ variant: String) -> Bool { localFolder(for: variant) != nil }

    func prepare(onEvent: @escaping @Sendable (PrepareEvent) -> Void) async throws {
        if kit != nil { return }

        let folder: URL
        if let local = Self.localFolder(for: variant) {
            folder = local
        } else {
            Log.model.info("Downloading Whisper model \(self.variant)")
            onEvent(.downloading(0))
            folder = try await WhisperKit.download(
                variant: variant,
                downloadBase: AppPaths.models,
                from: Self.repo,
                progressCallback: { progress in onEvent(.downloading(progress.fractionCompleted)) }
            )
        }

        onEvent(.loading)
        Log.model.info("Loading Whisper model from \(folder.path)")
        let config = WhisperKitConfig(
            model: variant,
            downloadBase: AppPaths.models,
            modelRepo: Self.repo,
            modelFolder: folder.path,
            verbose: false,
            logLevel: .error,
            prewarm: true,
            load: true,
            download: false
        )
        kit = try await WhisperKit(config)
        Log.model.notice("Whisper model \(self.variant) ready")
    }

    func transcribe(_ samples: [Float], vocabulary: [String]) async throws -> String {
        guard let kit else { throw EngineError.notReady }
        var options = DecodingOptions(
            task: .transcribe,
            language: "en",
            temperature: 0,
            usePrefillPrompt: true,
            skipSpecialTokens: true,
            withoutTimestamps: true,
            chunkingStrategy: .vad
        )
        // Whisper treats prompt text as "what came before", which nudges it toward these spellings.
        if !vocabulary.isEmpty, let tokenizer = kit.tokenizer {
            let prompt = " " + vocabulary.prefix(60).joined(separator: ", ") + "."
            let tokens = tokenizer.encode(text: prompt).filter { $0 < tokenizer.specialTokens.specialTokenBegin }
            options.promptTokens = Array(tokens.prefix(180))
        }
        // Whisper decodes 30-second windows. Across window boundaries the larger models sometimes
        // drop the end or middle of a long dictation, so long audio is split here at natural
        // pauses into pieces that each fit in one window.
        options.chunkingStrategy = ChunkingStrategy.none
        var texts: [String] = []
        for piece in AudioChunker.split(samples, sampleRate: 16_000) {
            let results = try await kit.transcribe(audioArray: piece, decodeOptions: options)
            texts.append(results.map(\.text).joined(separator: " "))
        }
        return texts.joined(separator: " ")
    }

    enum EngineError: LocalizedError {
        case notReady
        var errorDescription: String? { "The speech model isn't loaded yet." }
    }
}
