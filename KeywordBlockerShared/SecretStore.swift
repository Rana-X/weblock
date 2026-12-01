import Foundation
import Security

public protocol SecretStore: AnyObject {
    func read(account: String) -> Data?
    func write(_ data: Data, account: String) throws
    func delete(account: String) throws
}

public struct SecretStoreError: Error, Equatable, LocalizedError {
    public let status: OSStatus
    public var errorDescription: String? { "Keychain error \(status)" }
}

/// Keychain storage. Readable after first unlock, never leaves this device, never in backups.
public final class KeychainSecretStore: SecretStore {
    private let service: String

    public init(service: String = AppConfiguration.keychainService) {
        self.service = service
    }

    private func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    public func read(account: String) -> Data? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return nil }
        return result as? Data
    }

    public func write(_ data: Data, account: String) throws {
        let query = baseQuery(account: account)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess { return }
        guard updateStatus == errSecItemNotFound else {
            throw SecretStoreError(status: updateStatus)
        }

        var addQuery = query
        attributes.forEach { addQuery[$0.key] = $0.value }
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw SecretStoreError(status: addStatus)
        }
    }

    public func delete(account: String) throws {
        let status = SecItemDelete(baseQuery(account: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw SecretStoreError(status: status)
        }
    }
}

/// For tests and previews.
public final class InMemorySecretStore: SecretStore {
    private var storage: [String: Data] = [:]
    public init() {}
    public func read(account: String) -> Data? { storage[account] }
    public func write(_ data: Data, account: String) throws { storage[account] = data }
    public func delete(account: String) throws { storage[account] = nil }
}

/// Friend passcode: set once, verify, change only when unlocked.
public final class PasscodeVault {
    private let store: SecretStore
    private let account: String
    private let iterations: Int
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(
        store: SecretStore = KeychainSecretStore(),
        account: String = AppConfiguration.keychainPasscodeAccount,
        iterations: Int = PasscodeHasher.defaultIterations
    ) {
        self.store = store
        self.account = account
        self.iterations = iterations
    }

    public var hasPasscode: Bool {
        record() != nil
    }

    public func record() -> PasscodeRecord? {
        guard let data = store.read(account: account) else { return nil }
        return try? decoder.decode(PasscodeRecord.self, from: data)
    }

    public func setPasscode(_ passcode: String) throws {
        let record = PasscodeHasher.makeRecord(for: passcode, iterations: iterations)
        try store.write(try encoder.encode(record), account: account)
    }

    public func verify(_ passcode: String) -> Bool {
        guard let record = record() else { return false }
        return PasscodeHasher.verify(passcode, against: record)
    }

    public func clear() throws {
        try store.delete(account: account)
    }
}
