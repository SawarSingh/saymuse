import Foundation

/// UserDefaults keys. Views bind to these with `@AppStorage`; non-UI code reads them via `Prefs`.
enum PrefKey {
    static let hotkey = "hotkey"
    static let model = "model"
    static let cleanupEnabled = "cleanupEnabled"   // legacy (before providers)
    static let cleanupProvider = "cleanupProvider"
    static let ollamaModel = "ollamaModel"
    static let geminiModel = "geminiModel"
    static let removeFillers = "removeFillers"
    static let skipCleanupInAIChat = "skipCleanupInAIChat"
    static let formatLists = "formatLists"
    static let playSounds = "playSounds"
    static let trailingSpace = "trailingSpace"
    static let onboardingComplete = "onboardingComplete"
    static let doubleTapHandsFree = "doubleTapHandsFree"
    static let learnCorrections = "learnCorrections"
    static let suggestWords = "suggestWords"
    static let adaptStyle = "adaptStyle"
    static let learnFromHistory = "learnFromHistory"
    /// Developer hook: when set to an audio file path, a dictation uses that file instead of the mic.
    static let debugAudioFile = "debugAudioFile"
}

enum Prefs {
    private static var d: UserDefaults { .standard }

    static func registerDefaults() {
        d.register(defaults: [
            PrefKey.hotkey: HotkeyChoice.fn.rawValue,
            PrefKey.model: WhisperModelOption.defaultID,
            PrefKey.cleanupEnabled: true,
            PrefKey.cleanupProvider: CleanupProvider.local.rawValue,
            PrefKey.ollamaModel: OllamaCleanup.defaultModel,
            PrefKey.geminiModel: GeminiCleanup.defaultModel,
            PrefKey.removeFillers: true,
            PrefKey.skipCleanupInAIChat: true,
            PrefKey.formatLists: true,
            PrefKey.playSounds: true,
            PrefKey.trailingSpace: true,
            PrefKey.onboardingComplete: false,
            PrefKey.doubleTapHandsFree: true,
            PrefKey.learnCorrections: true,
            PrefKey.suggestWords: true,
            PrefKey.adaptStyle: true,
            PrefKey.learnFromHistory: true,
        ])
    }

    static var hotkey: HotkeyChoice { HotkeyChoice(rawValue: d.string(forKey: PrefKey.hotkey) ?? "") ?? .fn }
    static var model: String { d.string(forKey: PrefKey.model) ?? WhisperModelOption.defaultID }
    static var cleanupProvider: CleanupProvider {
        CleanupProvider(rawValue: d.string(forKey: PrefKey.cleanupProvider) ?? "") ?? .local
    }
    static var ollamaModel: String { d.string(forKey: PrefKey.ollamaModel) ?? OllamaCleanup.defaultModel }
    static var geminiModel: String { d.string(forKey: PrefKey.geminiModel) ?? GeminiCleanup.defaultModel }
    static var removeFillers: Bool { d.bool(forKey: PrefKey.removeFillers) }
    static var skipCleanupInAIChat: Bool { d.bool(forKey: PrefKey.skipCleanupInAIChat) }
    static var formatLists: Bool { d.bool(forKey: PrefKey.formatLists) }

    /// Users who saved a Claude key before providers existed keep using Claude.
    static func migrate() {
        if d.object(forKey: PrefKey.cleanupProvider) == nil, Keychain.hasAPIKey {
            d.set(d.bool(forKey: PrefKey.cleanupEnabled) ? CleanupProvider.claude.rawValue : CleanupProvider.off.rawValue,
                  forKey: PrefKey.cleanupProvider)
        }
    }
    static var playSounds: Bool { d.bool(forKey: PrefKey.playSounds) }
    static var trailingSpace: Bool { d.bool(forKey: PrefKey.trailingSpace) }
    static var doubleTapHandsFree: Bool { d.bool(forKey: PrefKey.doubleTapHandsFree) }
    static var learnCorrections: Bool { d.bool(forKey: PrefKey.learnCorrections) }
    static var suggestWords: Bool { d.bool(forKey: PrefKey.suggestWords) }
    static var adaptStyle: Bool { d.bool(forKey: PrefKey.adaptStyle) }
    static var learnFromHistory: Bool { d.bool(forKey: PrefKey.learnFromHistory) }
    static var onboardingComplete: Bool {
        get { d.bool(forKey: PrefKey.onboardingComplete) }
        set { d.set(newValue, forKey: PrefKey.onboardingComplete) }
    }
    static var debugAudioFile: String? {
        guard let p = d.string(forKey: PrefKey.debugAudioFile), !p.isEmpty else { return nil }
        return p
    }
}

enum AppPaths {
    static var support: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Saymuse", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    static var models: URL {
        let dir = support.appendingPathComponent("Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    static var history: URL { support.appendingPathComponent("history.json") }
}
