import Foundation
import Security

/// Small key → data store for secrets (the vault-code hash and lockout state).
public protocol SecureStore: AnyObject {
    func data(forKey key: String) -> Data?
    /// `nil` deletes.
    func setData(_ data: Data?, forKey key: String) throws
}

public struct KeychainError: LocalizedError, Equatable {
    public let status: OSStatus
    public var errorDescription: String? { "Keychain error \(status)." }
}

/// Generic-password Keychain items, **this device only** (never synced, not in backups
/// restored to another phone), readable after the first unlock since boot.
public final class KeychainSecureStore: SecureStore {
    public static let defaultService = "com.ranax.weblock.vault"
    private let service: String

    public init(service: String = KeychainSecureStore.defaultService) {
        self.service = service
    }

    private func query(_ key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
    }

    public func data(forKey key: String) -> Data? {
        var query = query(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    public func setData(_ data: Data?, forKey key: String) throws {
        guard let data else {
            let status = SecItemDelete(query(key) as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError(status: status) }
            return
        }

        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        var status = SecItemUpdate(query(key) as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var add = query(key)
            add.merge(attributes) { _, new in new }
            status = SecItemAdd(add as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }
}

/// In-memory store for tests and DEBUG demo screens. Never touches the Keychain.
public final class InMemorySecureStore: SecureStore {
    private var values: [String: Data] = [:]
    /// Tests: make every write fail.
    public var failWrites = false

    public init(values: [String: Data] = [:]) {
        self.values = values
    }

    public func data(forKey key: String) -> Data? { values[key] }

    public func setData(_ data: Data?, forKey key: String) throws {
        if failWrites { throw KeychainError(status: errSecIO) }
        values[key] = data
    }
}
