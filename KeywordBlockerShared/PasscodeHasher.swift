import CommonCrypto
import Foundation
import Security

/// Salted, slow hash of the friend passcode (PBKDF2-HMAC-SHA256).
public struct PasscodeRecord: Codable, Equatable, Sendable {
    public var salt: Data
    public var hash: Data
    public var iterations: Int

    public init(salt: Data, hash: Data, iterations: Int) {
        self.salt = salt
        self.hash = hash
        self.iterations = iterations
    }
}

public enum PasscodeHasher {
    public static let defaultIterations = 200_000
    public static let saltLength = 16
    public static let hashLength = 32
    public static let minimumLength = 4

    public static func isAcceptable(_ passcode: String) -> Bool {
        passcode.trimmingCharacters(in: .whitespacesAndNewlines).count >= minimumLength
    }

    public static func makeSalt(length: Int = saltLength) -> Data {
        var bytes = [UInt8](repeating: 0, count: length)
        let status = SecRandomCopyBytes(kSecRandomDefault, length, &bytes)
        if status != errSecSuccess {
            // Fallback should never be needed, but never return an all-zero salt.
            for index in bytes.indices { bytes[index] = UInt8.random(in: 0...255) }
        }
        return Data(bytes)
    }

    public static func hash(
        _ passcode: String,
        salt: Data,
        iterations: Int = defaultIterations
    ) -> Data {
        let password = Array(passcode.utf8)
        var derived = [UInt8](repeating: 0, count: hashLength)
        let saltBytes = [UInt8](salt)

        let status = password.withUnsafeBufferPointer { passwordBuffer in
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2),
                passwordBuffer.baseAddress.map { UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self) },
                password.count,
                saltBytes,
                saltBytes.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                UInt32(iterations),
                &derived,
                derived.count
            )
        }

        precondition(status == kCCSuccess, "PBKDF2 failed with status \(status)")
        return Data(derived)
    }

    public static func makeRecord(
        for passcode: String,
        iterations: Int = defaultIterations
    ) -> PasscodeRecord {
        let salt = makeSalt()
        return PasscodeRecord(salt: salt, hash: hash(passcode, salt: salt, iterations: iterations), iterations: iterations)
    }

    public static func verify(_ passcode: String, against record: PasscodeRecord) -> Bool {
        let candidate = hash(passcode, salt: record.salt, iterations: record.iterations)
        return constantTimeEquals(candidate, record.hash)
    }

    static func constantTimeEquals(_ lhs: Data, _ rhs: Data) -> Bool {
        guard lhs.count == rhs.count else { return false }
        var difference: UInt8 = 0
        for (a, b) in zip(lhs, rhs) {
            difference |= a ^ b
        }
        return difference == 0
    }
}
