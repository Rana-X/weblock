import Foundation
import Testing

#if canImport(KeywordBlockerCore)
@testable import KeywordBlockerCore
#elseif canImport(KeywordBlockerApp)
@testable import KeywordBlockerApp
#endif

struct PasscodeHashTests {
    // Low iteration count keeps tests fast; production uses PasscodeHasher.defaultIterations.
    let iterations = 1_000

    @Test
    func hashIsDeterministicForSameSalt() {
        let salt = Data(repeating: 7, count: 16)
        let a = PasscodeHasher.hash("4821", salt: salt, iterations: iterations)
        let b = PasscodeHasher.hash("4821", salt: salt, iterations: iterations)
        #expect(a == b)
        #expect(a.count == 32)
    }

    @Test
    func knownPBKDF2Vector() {
        // RFC 7914 §11 PBKDF2-HMAC-SHA256 test vector ("passwd", "salt", c=1), first 32 bytes.
        let derived = PasscodeHasher.hash("passwd", salt: Data("salt".utf8), iterations: 1)
        let hex = derived.map { String(format: "%02x", $0) }.joined()
        #expect(hex == "55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc")
    }

    @Test
    func differentSaltsGiveDifferentHashes() {
        let a = PasscodeHasher.makeRecord(for: "4821", iterations: iterations)
        let b = PasscodeHasher.makeRecord(for: "4821", iterations: iterations)
        #expect(a.salt != b.salt)
        #expect(a.hash != b.hash)
        #expect(a.salt.count == PasscodeHasher.saltLength)
    }

    @Test
    func verifyAcceptsRightAndRejectsWrong() {
        let record = PasscodeHasher.makeRecord(for: "friend-1234", iterations: iterations)
        #expect(PasscodeHasher.verify("friend-1234", against: record))
        #expect(!PasscodeHasher.verify("friend-1235", against: record))
        #expect(!PasscodeHasher.verify("", against: record))
    }

    @Test
    func recordNeverContainsThePlaintext() throws {
        let record = PasscodeHasher.makeRecord(for: "997755", iterations: iterations)
        let encoded = try JSONEncoder().encode(record)
        let text = String(decoding: encoded, as: UTF8.self)
        #expect(!text.contains("997755"))
        #expect(!encoded.contains(Data("997755".utf8)))
    }

    @Test
    func minimumLengthIsEnforced() {
        #expect(!PasscodeHasher.isAcceptable("123"))
        #expect(!PasscodeHasher.isAcceptable("   "))
        #expect(PasscodeHasher.isAcceptable("1234"))
    }

    @Test
    func vaultSetVerifyAndClear() throws {
        let vault = PasscodeVault(store: InMemorySecretStore(), iterations: iterations)
        #expect(!vault.hasPasscode)
        #expect(!vault.verify("anything"))

        try vault.setPasscode("2468")
        #expect(vault.hasPasscode)
        #expect(vault.verify("2468"))
        #expect(!vault.verify("1357"))

        try vault.clear()
        #expect(!vault.hasPasscode)
    }

    @Test
    func constantTimeCompareHandlesLengthMismatch() {
        #expect(!PasscodeHasher.constantTimeEquals(Data([1, 2]), Data([1, 2, 3])))
        #expect(PasscodeHasher.constantTimeEquals(Data([1, 2, 3]), Data([1, 2, 3])))
    }
}
