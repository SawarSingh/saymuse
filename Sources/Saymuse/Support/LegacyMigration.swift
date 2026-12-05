import Foundation
import Security

/// Saymuse was called Murmur before version 0.2. On first launch, carry over what the old app
/// saved: the data folder (speech models, dictionary, snippets, history, what it learned), the
/// settings, and the Claude API key. Runs once; anything already present for Saymuse wins.
enum LegacyMigration {
    private static let oldBundleID = "dev.murmur.Murmur"
    private static let oldFolder = "Murmur"
    private static let doneKey = "migratedFromMurmur"

    static func runIfNeeded() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: doneKey) else { return }
        moveDataFolder()
        copySettings(into: defaults)
        copyAPIKey()
        defaults.set(true, forKey: doneKey)
    }

    private static func moveDataFolder() {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let old = base.appendingPathComponent(oldFolder, isDirectory: true)
        let new = base.appendingPathComponent("Saymuse", isDirectory: true)
        guard fm.fileExists(atPath: old.path) else { return }
        if !fm.fileExists(atPath: new.path) {
            try? fm.moveItem(at: old, to: new)
            return
        }
        // Both exist (Saymuse was opened before): move over only what Saymuse doesn't have yet.
        let items = (try? fm.contentsOfDirectory(atPath: old.path)) ?? []
        for name in items where !fm.fileExists(atPath: new.appendingPathComponent(name).path) {
            try? fm.moveItem(at: old.appendingPathComponent(name), to: new.appendingPathComponent(name))
        }
    }

    private static func copySettings(into defaults: UserDefaults) {
        guard let old = defaults.persistentDomain(forName: oldBundleID) else { return }
        // Permissions belong to the app's identity, so macOS asks for them again: let the setup
        // guide run so it can walk through Microphone and Accessibility once more.
        let skip: Set<String> = ["onboardingComplete", "debugHooks", "debugAudioFile"]
        for (key, value) in old where !skip.contains(key) && defaults.object(forKey: key) == nil {
            defaults.set(value, forKey: key)
        }
    }

    private static func copyAPIKey() {
        guard !Keychain.hasAPIKey else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: oldBundleID,
            kSecAttrAccount as String: "anthropic-api-key",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data, let key = String(data: data, encoding: .utf8), !key.isEmpty
        else { return }
        Keychain.setAPIKey(key)
    }
}
