import Foundation
import CryptoKit
import Security
import CArgon2

public enum VaultError: LocalizedError {
    case invalid(String), locked, authentication, io(String)
    public var errorDescription: String? {
        switch self {
        case .invalid(let s), .io(let s): return s
        case .locked: return "密码库已锁定，请先解锁。"
        case .authentication: return "口令不正确，或文件已损坏／被修改。"
        }
    }
}
public struct KDF: Codable, Equatable {
    public var memory: UInt32 = 65536
    public var iterations: UInt32 = 3
    public var lanes: UInt32 = 4
    public init(memory: UInt32 = 65536, iterations: UInt32 = 3, lanes: UInt32 = 4) {
        self.memory = memory; self.iterations = iterations; self.lanes = lanes
    }
}
public enum Crypto {
    public static func random(_ count: Int) throws -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        guard SecRandomCopyBytes(kSecRandomDefault, count, &bytes) == errSecSuccess else { throw VaultError.invalid("系统随机源不可用。") }
        return Data(bytes)
    }
    public static func derive(_ password: String, salt: Data, parameters p: KDF) throws -> SymmetricKey {
        guard salt.count == 16, (8192...262144).contains(p.memory), (1...10).contains(p.iterations), (1...8).contains(p.lanes), password.utf8.count <= 4096 else { throw VaultError.invalid("不支持或过大的密钥派生参数。") }
        var output = [UInt8](repeating: 0, count: 32)
        let pwd = Data(password.utf8)
        let status = pwd.withUnsafeBytes { pw in salt.withUnsafeBytes { s in
            argon2id_hash_raw(p.iterations, p.memory, p.lanes, pw.baseAddress, pwd.count, s.baseAddress, salt.count, &output, 32)
        }}
        guard status == ARGON2_OK.rawValue else { throw VaultError.invalid("密钥派生失败。") }
        defer { _ = output.withUnsafeMutableBytes { $0.initializeMemory(as: UInt8.self, repeating: 0) } }
        return SymmetricKey(data: output)
    }
    public static func seal(_ data: Data, key: SymmetricKey, context: String) throws -> Data {
        guard let value = try AES.GCM.seal(data, using: key, authenticating: Data(context.utf8)).combined else { throw VaultError.authentication }
        return value
    }
    public static func open(_ data: Data, key: SymmetricKey, context: String) throws -> Data {
        do { return try AES.GCM.open(AES.GCM.SealedBox(combined: data), using: key, authenticating: Data(context.utf8)) }
        catch { throw VaultError.authentication }
    }
    public static func password(length: Int = 20, upper: Bool = true, lower: Bool = true, digits: Bool = true, symbols: Bool = true) throws -> String {
        let groups = [(upper,"ABCDEFGHJKLMNPQRSTUVWXYZ"),(lower,"abcdefghijkmnopqrstuvwxyz"),(digits,"23456789"),(symbols,"!@#$%&*+-_=?")].filter(\.0).map { Array($0.1) }
        guard !groups.isEmpty, (8...128).contains(length) else { throw VaultError.invalid("请选择字符类型，长度应为 8–128。") }
        func pick(_ n: Int) throws -> Int {
            let limit = 256 - 256 % n
            while true { let b = Int(try random(1)[0]); if b < limit { return b % n } }
        }
        var chars = try groups.map { try $0[pick($0.count)] }
        let pool = groups.flatMap { $0 }
        while chars.count < length { chars.append(try pool[pick(pool.count)]) }
        for i in stride(from: chars.count - 1, through: 1, by: -1) { chars.swapAt(i, try pick(i + 1)) }
        return String(chars)
    }
}
