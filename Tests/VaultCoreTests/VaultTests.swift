import Foundation
func XCTAssertTrue(_ value: Bool, file: StaticString = #file, line: UInt = #line) { precondition(value, "assert true failed", file: file, line: line) }
func XCTAssertFalse(_ value: Bool, file: StaticString = #file, line: UInt = #line) { XCTAssertTrue(!value, file: file, line: line) }
func XCTAssertEqual<T: Equatable>(_ a: T, _ b: T, file: StaticString = #file, line: UInt = #line) { precondition(a == b, "equality failed", file: file, line: line) }
func XCTAssertThrowsError<T>(_ expression: @autoclosure () throws -> T, file: StaticString = #file, line: UInt = #line) { do { _ = try expression() } catch { return }; preconditionFailure("expected error", file: file, line: line) }
import CryptoKit
import VaultCore
final class VaultTests {
    let pass = "test-only passphrase 123"
    func location() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("test.vault") }
    func make() throws -> Vault { try Vault.create(at: location(), name: "测试身份", password: pass, parameters: KDF(memory: 8192, iterations: 1, lanes: 1)) }
    func testRoundTripAndNoPlaintext() throws {
        let v = try make(); var e = Entry(title: "私密网站", username: "secret-user", note: "private-note")
        try v.upsert(e, password: "secret-password"); e = v.entries[0]
        let bytes = try Data(contentsOf: v.location)
        for word in ["私密网站", "secret-user", "private-note", "secret-password", "测试身份"] { XCTAssertFalse(String(decoding: bytes, as: UTF8.self).contains(word)) }
        v.lock(); XCTAssertThrowsError(try v.secret(for: e)); XCTAssertTrue(v.entries.isEmpty)
        let other = try Vault.read(v.location); try other.unlock(pass)
        XCTAssertEqual(try other.secret(for: other.entries[0]).password, "secret-password")
        XCTAssertThrowsError(try other.unlock("wrong")); XCTAssertFalse(other.isUnlocked)
    }
    func testTamperingAndHeaderBinding() throws {
        let v = try make(); var env = v.envelope
        env.id = UUID(); let url = location(); try Vault.atomicWrite(JSONEncoder().encode(env), to: url)
        XCTAssertThrowsError(try Vault.read(url).unlock(pass))
        env = v.envelope; env.content[env.content.count - 1] ^= 1
        try Vault.atomicWrite(JSONEncoder().encode(env), to: url)
        XCTAssertThrowsError(try Vault.read(url).unlock(pass))
    }
    func testChangePasswordBackupAndIsolation() throws {
        let v = try make(); try v.upsert(Entry(title: "A", username: "u"), password: "pwd")
        let backup = try v.backup(password: "backup-only phrase 123")
        try v.changePassword("new long password 456")
        let reopened = try Vault.read(v.location)
        XCTAssertThrowsError(try reopened.unlock(pass)); try reopened.unlock("new long password 456")
        let url = location(); try Vault.atomicWrite(backup, to: url)
        let restored = try Vault.read(url); try restored.unlock("backup-only phrase 123")
        XCTAssertEqual(try restored.secret(for: restored.entries[0]).password, "pwd")
        let second = try make(); XCTAssertThrowsError(try second.secret(for: v.entries[0]))
    }
    func testHistoryAndOrdering() throws {
        let v = try make(); let a = Entry(title: "A", username: "a"), b = Entry(title: "B", username: "b")
        try v.upsert(a, password: "one"); try v.upsert(b, password: "two")
        try v.upsert(v.entries[0], password: "three")
        XCTAssertEqual(try v.secret(for: v.entries[0]).history, ["one"])
        try v.move(b.id, by: -1); XCTAssertEqual(v.entries[0].id, b.id)
        try v.remove(a.id); XCTAssertEqual(v.entries.count, 1)
    }
    func testCSV() throws {
        let e = Entry(title: "中文,\"站点\"", username: "u", url: "https://example.com", note: "第一行\n第二行")
        let rows = try CSV.load(CSV.export([ImportRow(entry: e, password: " p,\"a\" \n")])).rows
        XCTAssertEqual(rows.count, 1); XCTAssertEqual(rows[0].entry.note, e.note); XCTAssertEqual(rows[0].password, " p,\"a\" \n")
        let bomPassword = "x\u{FEFF}y"
        XCTAssertEqual(try CSV.load(CSV.export([ImportRow(entry:e,password:bomPassword)])).rows[0].password,bomPassword)
        XCTAssertThrowsError(try CSV.parse("a,b\n\"unclosed"))
        XCTAssertEqual(try CSV.load("name,url,username,password\nsite,https://a.test,user,pwd").rows.count, 1)
    }
    func testKDFBoundsAndGenerator() throws {
        XCTAssertThrowsError(try Crypto.derive(pass, salt: Data(repeating: 0, count: 16), parameters: KDF(memory: UInt32.max)))
        for _ in 0..<20 {
            let p = try Crypto.password(length: 30); XCTAssertEqual(p.count, 30)
            XCTAssertTrue(p.contains(where: \.isUppercase)); XCTAssertTrue(p.contains(where: \.isLowercase)); XCTAssertTrue(p.contains(where: \.isNumber))
        }
        XCTAssertThrowsError(try Crypto.password(upper: false, lower: false, digits: false, symbols: false))
    }
}

@main struct TestRunner {
    static func main() async throws {
        let t = VaultTests()
        let cases: [(String, () throws -> Void)] = [
            ("full data-key rotation", t.testKeyRotation),
            ("official Argon2id vector", t.testOfficialArgonVector),
            ("stale writes + file permissions + truncation", t.testStaleWritesAndPermissions),
            ("batch import + restored history", t.testImportAndRestoreHistory),
            ("origin matching + DAV path validation", t.testURLAndDAVValidation),
            ("Python/Swift legacy migration + source unchanged", t.testLegacyPythonAndSwift),
            ("roundtrip + no plaintext + lock", t.testRoundTripAndNoPlaintext),
            ("tampering + header binding", t.testTamperingAndHeaderBinding),
            ("password rotation + backup + isolation", t.testChangePasswordBackupAndIsolation),
            ("history + ordering", t.testHistoryAndOrdering),
            ("CSV roundtrip + malformed input", t.testCSV),
            ("KDF limits + random password policy", t.testKDFBoundsAndGenerator)
        ]
        for (name, run) in cases { try run(); print("PASS: \(name)") }
        try await t.testBackupTransport()
        print("All \(cases.count + 1) test groups passed.")
    }
}
