import Foundation
import CryptoKit

public struct Entry: Codable, Identifiable, Equatable {
    public var id: UUID = UUID()
    public var title: String
    public var username: String
    public var url: String
    public var note: String
    public var tags: String = ""
    public var favorite: Bool = false
    public var deleted: Bool = false
    public var created: Date = Date()
    public var modified: Date = Date()
    public var icon: Data? = nil
    public var secret: Data = Data()
    public init(title: String, username: String, url: String = "", note: String = "") {
        self.title = title; self.username = username; self.url = url; self.note = note
    }
}
public struct Secret: Codable {
    public var password: String
    public var history: [String] = []
    public init(password: String, history: [String] = []) { self.password = password; self.history = history }
}
public struct VaultProfile: Codable, Equatable {
    public var subtitle: String = "独立身份 · 离线本机"
    public var symbol: String = "lock.shield.fill"
    public var colorIndex: Int = 0
    public var avatar: Data? = nil
    public init(subtitle: String = "独立身份 · 离线本机", symbol: String = "lock.shield.fill", colorIndex: Int = 0, avatar: Data? = nil) {
        self.subtitle = subtitle; self.symbol = symbol; self.colorIndex = colorIndex; self.avatar = avatar
    }
}
public struct Payload: Codable {
    public var name: String
    public var entries: [Entry]
    public var profile: VaultProfile? = nil
}
public struct Envelope: Codable {
    public var format: String = "account-native"
    public var version: Int = 1
    public var id: UUID
    public var kdf: KDF
    public var salt: Data
    public var wrappedKey: Data
    public var content: Data
    var context: String { "\(format)|\(version)|\(id.uuidString)|argon2id-v19|\(kdf.memory)|\(kdf.iterations)|\(kdf.lanes)|\(salt.base64EncodedString())" }
}
public final class Vault {
    public let location: URL
    public private(set) var envelope: Envelope
    public private(set) var payload: Payload?
    private var key: SymmetricKey?
    private let encoder = JSONEncoder()
    private let stateLock = NSRecursiveLock()
    public var isUnlocked: Bool { stateLock.withLock { key != nil && payload != nil } }
    public var entries: [Entry] { stateLock.withLock { payload?.entries ?? [] } }
    public var name: String { stateLock.withLock { payload?.name ?? "已锁定的密码库" } }
    public var profile: VaultProfile { stateLock.withLock { payload?.profile ?? VaultProfile() } }
    private init(location: URL, envelope: Envelope) { self.location = location; self.envelope = envelope }
    public static func read(_ url: URL) throws -> Vault {
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= 64 * 1024 * 1024 else { throw VaultError.invalid("密码库超出 64 MB 限制。") }
        let value = try JSONDecoder().decode(Envelope.self, from: Data(contentsOf: url))
        guard value.format == "account-native", value.version == 1, value.wrappedKey.count == 60 else { throw VaultError.invalid("不支持的密码库格式。") }
        return Vault(location: url, envelope: value)
    }
    public static func passphraseIssue(_ password: String) -> String? {
        guard password.count >= 8 else { return "口令至少需要 8 个字符。" }
        guard password.contains(where: \.isLetter), password.contains(where: \.isNumber) else { return "口令需要同时包含字母和数字。" }
        return nil
    }
    static func validatePassphrase(_ password: String) throws {
        if let issue = passphraseIssue(password) { throw VaultError.invalid(issue) }
    }
    public static func create(at url: URL, name: String, password: String, parameters: KDF = KDF()) throws -> Vault {
        guard !FileManager.default.fileExists(atPath: url.path) else { throw VaultError.invalid("目标文件已存在。") }
        try validatePassphrase(password)
        let key = SymmetricKey(data: try Crypto.random(32))
        var env = Envelope(id: UUID(), kdf: parameters, salt: try Crypto.random(16), wrappedKey: Data(), content: Data())
        let derived = try Crypto.derive(password, salt: env.salt, parameters: parameters)
        env.wrappedKey = try Crypto.seal(key.withUnsafeBytes { Data($0) }, key: derived, context: env.context + "|key")
        let vault = Vault(location: url, envelope: env)
        vault.key = key; vault.payload = Payload(name: name, entries: [])
        try vault.save()
        return vault
    }
    public func unlock(_ password: String) throws {
        try stateLock.withLock {
            lock()
            let derived = try Crypto.derive(password, salt: envelope.salt, parameters: envelope.kdf)
            let raw = try Crypto.open(envelope.wrappedKey, key: derived, context: envelope.context + "|key")
            try unlockWithKey(raw)
        }
    }
    public func unlockWithKey(_ raw: Data) throws {
        try stateLock.withLock {
            lock()
            guard raw.count == 32 else { throw VaultError.authentication }
            let candidate = SymmetricKey(data: raw)
            let data = try Crypto.open(envelope.content, key: candidate, context: envelope.context + "|content")
            let decoded = try JSONDecoder().decode(Payload.self, from: data)
            guard Set(decoded.entries.map(\.id)).count == decoded.entries.count else { throw VaultError.invalid("密码库包含重复记录标识。") }
            key = candidate; payload = decoded
        }
    }
    public func deviceKey() throws -> Data {
        try stateLock.withLock {
            guard let key else { throw VaultError.locked }
            return key.withUnsafeBytes { Data($0) }
        }
    }
    public func lock() { stateLock.withLock { payload = nil; key = nil } }
    public func secret(for entry: Entry) throws -> Secret {
        try stateLock.withLock {
            guard let key else { throw VaultError.locked }
            return try JSONDecoder().decode(Secret.self, from: Crypto.open(entry.secret, key: key, context: "\(envelope.id)|\(entry.id)|secret-v1"))
        }
    }
    private static func validateFields(_ entry: Entry, password: String? = nil) throws {
        guard entry.title.count <= 512, entry.username.utf8.count <= 4096, (password?.utf8.count ?? 0) <= 4096, entry.note.utf8.count <= 1024 * 1024 else { throw VaultError.invalid("账号字段过长。") }
    }
    public func upsert(_ entry: Entry, password: String) throws {
        try stateLock.withLock {
            try Self.validateFields(entry, password: password)
            guard let key, let old = payload else { throw VaultError.locked }
            var updated = entry
            var history: [String] = []
            if let existing = entries.first(where: { $0.id == entry.id }) {
                let previous = try secret(for: existing)
                history = previous.history
                if previous.password != password { history.insert(previous.password, at: 0) }
            }
            updated.modified = Date()
            updated.secret = try Crypto.seal(encoder.encode(Secret(password: password, history: Array(history.prefix(5)))), key: key, context: "\(envelope.id)|\(updated.id)|secret-v1")
            if let index = payload?.entries.firstIndex(where: { $0.id == entry.id }) { payload?.entries[index] = updated }
            else { payload?.entries.append(updated) }
            do { try save() } catch { payload = old; throw error }
        }
    }
    public func updateProfile(name: String, profile: VaultProfile) throws {
        try stateLock.withLock {
            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedSubtitle = profile.subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedName.isEmpty, trimmedName.count <= 64, trimmedSubtitle.count <= 80 else {
                throw VaultError.invalid("身份名称或简介长度无效。")
            }
            if let avatar = profile.avatar {
                guard avatar.count <= 2 * 1024 * 1024 else { throw VaultError.invalid("头像图片不能超过 2 MB。") }
            }
            guard let old = payload else { throw VaultError.locked }
            var cleaned = profile
            cleaned.subtitle = trimmedSubtitle.isEmpty ? "独立身份 · 离线本机" : trimmedSubtitle
            payload?.name = trimmedName
            payload?.profile = cleaned
            do { try save() } catch { payload = old; throw error }
        }
    }
    public func updateMetadata(_ entry: Entry) throws {
        try stateLock.withLock {
            try Self.validateFields(entry)
            guard let old = payload, let index = payload?.entries.firstIndex(where: { $0.id == entry.id }) else { throw VaultError.locked }
            var value = entry; value.secret = old.entries[index].secret; value.modified = Date()
            payload?.entries[index] = value
            do { try save() } catch { payload = old; throw error }
        }
    }
    public func remove(_ id: UUID) throws {
        try stateLock.withLock {
            guard let old = payload else { throw VaultError.locked }
            payload?.entries.removeAll { $0.id == id }
            do { try save() } catch { payload = old; throw error }
        }
    }
    public func move(_ id: UUID, by offset: Int) throws {
        try stateLock.withLock {
            guard offset != 0 else { return }
            guard let old = payload, let i = old.entries.firstIndex(where: { $0.id == id }) else { throw VaultError.locked }
            let bucket = old.entries[i].deleted
            let step = offset > 0 ? 1 : -1
            var remaining = abs(offset)
            var target = i
            var cursor = i + step
            while old.entries.indices.contains(cursor), remaining > 0 {
                if old.entries[cursor].deleted == bucket {
                    target = cursor
                    remaining -= 1
                }
                cursor += step
            }
            guard target != i else { return }
            payload?.entries.swapAt(i, target)
            do { try save() } catch { payload = old; throw error }
        }
    }
    private func encoded(using env: Envelope) throws -> Data {
        guard let key, let payload else { throw VaultError.locked }
        var output = env
        output.content = try Crypto.seal(encoder.encode(payload), key: key, context: env.context + "|content")
        let data = try encoder.encode(output)
        guard data.count <= 64 * 1024 * 1024 else { throw VaultError.invalid("密码库超出 64 MB 限制，请移除部分图标或拆分密码库。") }
        return data
    }
    private func checkCurrent() throws {
        guard FileManager.default.fileExists(atPath: location.path) else {
            if !envelope.content.isEmpty { throw VaultError.io("密码库文件已被移走，请重新打开。") }; return
        }
        let disk = try Self.read(location).envelope
        guard disk.content == envelope.content, disk.wrappedKey == envelope.wrappedKey else { throw VaultError.io("密码库已在其他实例中更改。请锁定后重新打开，避免覆盖。") }
    }
    private func acquireWriteLock() throws -> Int32 {
        try FileManager.default.createDirectory(at: location.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let fd = open(location.path + ".lock", O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { throw VaultError.io("无法锁定密码库文件。") }
        guard flock(fd, LOCK_EX) == 0 else { close(fd); throw VaultError.io("无法锁定密码库文件。") }
        return fd
    }
    public func save() throws {
        try stateLock.withLock {
            let fd = try acquireWriteLock(); defer { flock(fd, LOCK_UN); close(fd) }
            try checkCurrent()
            let data = try encoded(using: envelope)
            try Self.atomicWrite(data, to: location)
            envelope = try JSONDecoder().decode(Envelope.self, from: data)
        }
    }
    public func changePassword(_ password: String) throws {
        try stateLock.withLock {
            let fd = try acquireWriteLock(); defer { flock(fd, LOCK_UN); close(fd) }
            try checkCurrent()
            guard let key else { throw VaultError.locked }
            try Self.validatePassphrase(password)
            var env = envelope; env.salt = try Crypto.random(16)
            let derived = try Crypto.derive(password, salt: env.salt, parameters: env.kdf)
            env.wrappedKey = try Crypto.seal(key.withUnsafeBytes { Data($0) }, key: derived, context: env.context + "|key")
            let data = try encoded(using: env)
            try Self.atomicWrite(data, to: location)
            envelope = try JSONDecoder().decode(Envelope.self, from: data)
        }
    }
    public func rotateDataKey(newPassword: String) throws {
        try stateLock.withLock {
            let fd = try acquireWriteLock(); defer { flock(fd, LOCK_UN); close(fd) }
            try checkCurrent()
            guard let oldPayload = payload else { throw VaultError.locked }
            try Self.validatePassphrase(newPassword)
            let replacement = SymmetricKey(data: try Crypto.random(32))
            var updated = oldPayload
            for i in updated.entries.indices {
                let original = updated.entries[i]
                updated.entries[i].secret = try Crypto.seal(encoder.encode(secret(for:original)),key:replacement,context:"\(envelope.id)|\(original.id)|secret-v1")
            }
            var env = envelope; env.salt = try Crypto.random(16)
            let derived = try Crypto.derive(newPassword,salt:env.salt,parameters:env.kdf)
            env.wrappedKey = try Crypto.seal(replacement.withUnsafeBytes { Data($0) },key:derived,context:env.context+"|key")
            env.content = try Crypto.seal(encoder.encode(updated),key:replacement,context:env.context+"|content")
            let data = try encoder.encode(env)
            guard data.count <= 64 * 1024 * 1024 else { throw VaultError.invalid("密码库超出 64 MB 限制，请移除部分图标或拆分密码库。") }
            try Self.atomicWrite(data,to:location)
            key = replacement; envelope = env; payload = updated
        }
    }
    public func backup(password: String) throws -> Data {
        try stateLock.withLock {
            guard let key else { throw VaultError.locked }
            try Self.validatePassphrase(password)
            var env = envelope; env.salt = try Crypto.random(16)
            let derived = try Crypto.derive(password, salt: env.salt, parameters: env.kdf)
            env.wrappedKey = try Crypto.seal(key.withUnsafeBytes { Data($0) }, key: derived, context: env.context + "|key")
            let data = try encoded(using: env)
            // Verify both layers before exposing any backup bytes.
            let check = try JSONDecoder().decode(Envelope.self, from: data)
            _ = try Crypto.open(check.content, key: key, context: check.context + "|content")
            return data
        }
    }
    public func importRows(_ rows: [ImportRow], skipDuplicates: Bool) throws {
        try stateLock.withLock {
            guard let key, let old = payload else { throw VaultError.locked }
            var updated = old
            for row in rows {
                try Self.validateFields(row.entry, password: row.password)
                if skipDuplicates && updated.entries.contains(where: { !$0.deleted && $0.url == row.entry.url && $0.username == row.entry.username }) { continue }
                var entry = row.entry; entry.id = UUID()
                entry.secret = try Crypto.seal(encoder.encode(Secret(password: row.password)), key: key, context: "\(envelope.id)|\(entry.id)|secret-v1")
                updated.entries.append(entry)
            }
            payload = updated
            do { try save() } catch { payload = old; throw error }
        }
    }
    public func restoreContents(from source: Vault) throws {
        try stateLock.withLock {
            guard let key, let old = payload else { throw VaultError.locked }
            var copied: [Entry] = []
            for original in source.entries {
                var e = original; e.id = UUID()
                e.secret = try Crypto.seal(encoder.encode(source.secret(for: original)), key: key, context: "\(envelope.id)|\(e.id)|secret-v1")
                copied.append(e)
            }
            payload?.entries = copied
            do { try save() } catch { payload = old; throw error }
        }
    }
    public static func atomicWrite(_ data: Data, to url: URL) throws {
        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // .atomic uses a sibling temporary file and rename. Protection applies before rename.
        let temp = dir.appendingPathComponent(".\(UUID().uuidString).tmp")
        guard FileManager.default.createFile(atPath: temp.path, contents: nil, attributes: [.posixPermissions: 0o600]) else { throw VaultError.io("无法创建临时文件。") }
        defer { try? FileManager.default.removeItem(at: temp) }
        let handle = try FileHandle(forWritingTo: temp)
        do { try handle.write(contentsOf: data); try handle.synchronize(); try handle.close() } catch { try? handle.close(); throw error }
        guard rename(temp.path, url.path) == 0 else { throw VaultError.io("无法原子保存文件。") }
    }
}
