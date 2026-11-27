import Foundation
import Security

/// The pairing token lives in the Mac keychain. It is not the login password.
enum MacSecretStore {
    private static let service = "wh.zhangjp.lockmini"
    private static let account = "pair-token"

    static func save(_ token: Data) {
        delete()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: token,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    static func load() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }

    static func delete() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

enum PresetStore {
    private static let key = "proximityPreset"

    static func load() -> ProximityPreset {
        guard UserDefaults.standard.object(forKey: key) != nil else { return .room }
        let raw = UserDefaults.standard.integer(forKey: key)
        return ProximityPreset(rawValue: UInt8(clamping: raw)) ?? .room
    }

    static func save(_ preset: ProximityPreset) {
        UserDefaults.standard.set(Int(preset.rawValue), forKey: key)
    }
}
