import AppKit

// `Saymuse --transcribe <audio file> [--model base.en]` transcribes a file and exits.
// Handy for checking the speech model from the command line without the UI.
let args = CommandLine.arguments
if let i = args.firstIndex(of: "--transcribe"), i + 1 < args.count {
    let file = URL(fileURLWithPath: args[i + 1])
    let model = args.firstIndex(of: "--model").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
        ?? WhisperModelOption.defaultID
    Task {
        do {
            let engine = WhisperKitEngine(variant: model)
            let started = Date()
            try await engine.prepare { event in
                if case .downloading(let p) = event { FileHandle.standardError.write("\rDownloading \(model): \(Int(p * 100))%".data(using: .utf8)!) }
            }
            FileHandle.standardError.write("\nModel ready in \(String(format: "%.1f", Date().timeIntervalSince(started)))s\n".data(using: .utf8)!)
            let samples = try AudioFileLoader.load(file)
            let vocab = args.firstIndex(of: "--vocab").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }?
                .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } ?? []
            let t0 = Date()
            let text = TranscriptPostProcessor.basic(try await engine.transcribe(samples, vocabulary: vocab))
            FileHandle.standardError.write("Transcribed \(String(format: "%.1f", Double(samples.count) / 16000))s of audio in \(String(format: "%.2f", Date().timeIntervalSince(t0)))s\n".data(using: .utf8)!)
            print(text)
            exit(0)
        } catch {
            FileHandle.standardError.write("Error: \(error.localizedDescription)\n".data(using: .utf8)!)
            exit(1)
        }
    }
    RunLoop.main.run()
}

// `Saymuse --cleanup-local "um some text" [--ollama-model qwen2.5:3b]` runs the filler remover and
// the local (Ollama) cleanup and prints the result with timing.
if let i = args.firstIndex(of: "--cleanup-local"), i + 1 < args.count {
    let text = args[i + 1]
    let model = args.firstIndex(of: "--ollama-model").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
        ?? OllamaCleanup.defaultModel
    Task {
        do {
            let stripped = TextRules.removeFillers(text)
            let started = Date()
            let out = try await OllamaCleanup.clean(stripped, model: model, context: .init(tone: .formal))
            FileHandle.standardError.write("fillers removed: \(stripped)\n\(model) took \(String(format: "%.2f", Date().timeIntervalSince(started)))s\n".data(using: .utf8)!)
            print(out)
            exit(0)
        } catch {
            FileHandle.standardError.write("Error: \(error.localizedDescription)\n".data(using: .utf8)!)
            exit(1)
        }
    }
    RunLoop.main.run()
}

// `Saymuse --cleanup "um some text"` runs the Claude cleanup pass on text and prints the result.
// Uses $ANTHROPIC_API_KEY if set, otherwise the key saved in Saymuse's Keychain item.
if let i = args.firstIndex(of: "--cleanup"), i + 1 < args.count {
    let text = args[i + 1]
    guard let key = ProcessInfo.processInfo.environment["ANTHROPIC_API_KEY"] ?? Keychain.apiKey else {
        FileHandle.standardError.write("No API key: set ANTHROPIC_API_KEY or save one in Saymuse › Settings › Cleanup.\n".data(using: .utf8)!)
        exit(1)
    }
    Task {
        do {
            print(try await CleanupService.clean(text, apiKey: key))
            exit(0)
        } catch {
            FileHandle.standardError.write("Error: \(error.localizedDescription)\n".data(using: .utf8)!)
            exit(1)
        }
    }
    RunLoop.main.run()
}

// `Saymuse --cleanup-gemini "um some text" [--gemini-model <id>]` runs the filler remover and the
// Gemini cleanup and prints the result with timing. Uses $GEMINI_API_KEY if set, otherwise the key
// saved in Saymuse's Keychain item. The key itself is never printed.
if let i = args.firstIndex(of: "--cleanup-gemini"), i + 1 < args.count {
    let text = args[i + 1]
    let model = args.firstIndex(of: "--gemini-model").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
        ?? Prefs.geminiModel
    guard let key = ProcessInfo.processInfo.environment["GEMINI_API_KEY"] ?? Keychain.geminiKey else {
        FileHandle.standardError.write("No Gemini key: set GEMINI_API_KEY or save one in Saymuse › Settings › Cleanup.\n".data(using: .utf8)!)
        exit(1)
    }
    Task {
        do {
            let stripped = TextRules.removeFillers(text)
            let started = Date()
            let out = try await GeminiCleanup.clean(stripped, apiKey: key, model: model, context: .init(tone: .formal))
            FileHandle.standardError.write("fillers removed: \(stripped)\n\(model) took \(String(format: "%.2f", Date().timeIntervalSince(started)))s\n".data(using: .utf8)!)
            print(out)
            exit(0)
        } catch {
            FileHandle.standardError.write("Error: \(error.localizedDescription)\n".data(using: .utf8)!)
            exit(1)
        }
    }
    RunLoop.main.run()
}

LegacyMigration.runIfNeeded()

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
