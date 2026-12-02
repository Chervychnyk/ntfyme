import Foundation
import Security

// Bearer tokens live here rather than in UserDefaults, so they never sit in
// a plaintext plist or in backups of the app container.
enum Keychain {
    private static let service = (Bundle.main.bundleIdentifier ?? "ntfyme") + ".token"

    private static func query(_ id: UUID) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: id.uuidString,
        ]
    }

    static func token(for id: UUID) -> String? {
        var q = query(id)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Stores the token, or deletes it when nil/empty. Returns false if the
    /// Keychain refused, so the caller can keep its own copy instead.
    @discardableResult
    static func setToken(_ token: String?, for id: UUID) -> Bool {
        guard let token, !token.isEmpty else {
            let status = SecItemDelete(query(id) as CFDictionary)
            return status == errSecSuccess || status == errSecItemNotFound
        }
        let data = Data(token.utf8)
        let status = SecItemUpdate(query(id) as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        guard status == errSecItemNotFound else { return status == errSecSuccess }
        var add = query(id)
        add[kSecValueData as String] = data
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }
}
