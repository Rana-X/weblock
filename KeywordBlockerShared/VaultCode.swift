import CommonCrypto
import Foundation
import Security

/// The 4-digit code from the Mac's Focus Locker Time Vault ("iPhone Screen Time code").
/// WebLock never stores the code: only a salted PBKDF2-SHA256 hash, in the Keychain
/// (this device only). Hashing for a password check is exempt from export rules.
public enum VaultCode {
    public static let length = 4
    /// ~0.1–0.3 s on an iPhone. Slows guessing; the lockout does the real work.
    public static let defaultIterations = 200_000
    public static let saltLength = 16
    public static let hashLength = 32

    /// Exactly 4 ASCII digits.
    public static func isValidFormat(_ code: String) -> Bool {
        code.unicodeScalars.count == length
            && code.unicodeScalars.allSatisfy { $0.value >= 48 && $0.value <= 57 }
    }

    /// Random salt from the system CSPRNG.
    public static func makeSalt(count: Int = saltLength) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        if status != errSecSuccess {
            // Practically never happens. Fall back to the Swift CSPRNG (also secure on Apple OSes).
            var rng = SystemRandomNumberGenerator()
            bytes = (0..<count).map { _ in UInt8.random(in: .min ... .max, using: &rng) }
        }
        return Data(bytes)
    }

    /// PBKDF2-HMAC-SHA256(code, salt, iterations) → 32 bytes.
    public static func derive(code: String, salt: Data, iterations: Int) -> Data {
        let password = Array(code.utf8)
        var derived = [UInt8](repeating: 0, count: hashLength)
        let status: Int32 = salt.withUnsafeBytes { saltBuffer in
            password.withUnsafeBufferPointer { passwordBuffer in
                passwordBuffer.baseAddress!.withMemoryRebound(to: CChar.self, capacity: password.count) { passwordPointer in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passwordPointer,
                        password.count,
                        saltBuffer.bindMemory(to: UInt8.self).baseAddress,
                        salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        UInt32(clamping: max(1, iterations)),
                        &derived,
                        derived.count
                    )
                }
            }
        }
        precondition(status == kCCSuccess, "PBKDF2 failed: \(status)")
        return Data(derived)
    }

    /// Compares every byte, so timing doesn't leak how much matched.
    public static func constantTimeEquals(_ lhs: Data, _ rhs: Data) -> Bool {
        guard lhs.count == rhs.count else { return false }
        var difference: UInt8 = 0
        for (a, b) in zip(lhs, rhs) {
            difference |= a ^ b
        }
        return difference == 0
    }
}

/// What the Keychain holds for the paired code. No code, only salt + hash.
public struct VaultCodeRecord: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    public var salt: Data
    public var hash: Data
    public var iterations: Int

    public init(version: Int = VaultCodeRecord.currentVersion, salt: Data, hash: Data, iterations: Int) {
        self.version = version
        self.salt = salt
        self.hash = hash
        self.iterations = iterations
    }

    /// `nil` unless `code` is exactly 4 digits.
    public static func make(
        code: String,
        salt: Data = VaultCode.makeSalt(),
        iterations: Int = VaultCode.defaultIterations
    ) -> VaultCodeRecord? {
        guard VaultCode.isValidFormat(code) else { return nil }
        return VaultCodeRecord(
            salt: salt,
            hash: VaultCode.derive(code: code, salt: salt, iterations: iterations),
            iterations: iterations
        )
    }

    public func matches(_ code: String) -> Bool {
        guard VaultCode.isValidFormat(code) else { return false }
        return VaultCode.constantTimeEquals(
            VaultCode.derive(code: code, salt: salt, iterations: iterations),
            hash
        )
    }
}
