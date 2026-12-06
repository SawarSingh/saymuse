import Foundation
import Security

/// Stores cleanup API keys in the login Keychain. Nothing is written to disk or the repo.
enum Keychain {
    private static let service = "dev.saymuse.Saymuse"
    private static let account = "anthropic-api-key"
    private static let geminiAccount = "gemini-api-key"

    static var apiKey: String? { read(account: account) }
    static var geminiKey: String? { read(account: geminiAccount) }

    static var hasAPIKey: Bool { apiKey != nil }
    static var hasGeminiKey: Bool { geminiKey != nil }

    @discardableResult
    static func setAPIKey(_ key: String) -> Bool {
        write(key, account: account, label: "Saymuse – Anthropic API key")
    }

    @discardableResult
    static func setGeminiKey(_ key: String) -> Bool {
        write(key, account: geminiAccount, label: "Saymuse – Gemini API key")
    }

    @discardableResult
    static func deleteAPIKey() -> Bool { delete(account: account) }

    @discardableResult
    static func deleteGeminiKey() -> Bool { delete(account: geminiAccount) }

    private static func read(account: String) -> String? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let key = String(data: data, encoding: .utf8),
              !key.isEmpty else { return nil }
        return key
    }

    private static func write(_ key: String, account: String, label: String) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return delete(account: account) }
        let data = Data(trimmed.utf8)
        let query = baseQuery(account: account)
        let update: [String: Any] = [kSecValueData as String: data]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var add = query
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            add[kSecAttrLabel as String] = label
            return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }

    @discardableResult
    private static func delete(account: String) -> Bool {
        let status = SecItemDelete(baseQuery(account: account) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    private static func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}
