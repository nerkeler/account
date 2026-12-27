import Foundation
import CommonCrypto
import CryptoKit
import CSQLite

public struct ImportRow: Identifiable {
    public let id = UUID()
    public var entry: Entry
    public var password: String
    public init(entry: Entry, password: String) { self.entry = entry; self.password = password }
}
public struct ImportResult {
    public var rows: [ImportRow] = []
    public var warnings: [String] = []
    public init() {}
}
public enum CSV {
    public static func parse(_ text: String) throws -> [[String]] {
        guard text.utf8.count <= 32 * 1024 * 1024 else { throw VaultError.invalid("CSV 超出 32 MB 限制。") }
        var source = text
        if source.first == "\u{FEFF}" { source.removeFirst() }
        let chars = Array(source)
        var rows: [[String]] = [], row: [String] = [], field = "", quoted = false, closed = false, i = 0
        while i < chars.count {
            let c = chars[i]
            if quoted {
                if c == "\"" {
                    if i + 1 < chars.count && chars[i+1] == "\"" { field.append("\""); i += 1 }
                    else { quoted = false; closed = true }
                } else { field.append(c) }
            } else if c == "," { row.append(field); field = ""; closed = false }
            else if c == "\n" || c == "\r" || c == "\r\n" {
                row.append(field); if row.contains(where: { !$0.isEmpty }) { rows.append(row) }; row = []; field = ""; closed = false
                if c == "\r" && i + 1 < chars.count && chars[i+1] == "\n" { i += 1 }
            } else if c == "\"" && field.isEmpty && !closed { quoted = true }
            else { guard !closed && c != "\"" else { throw VaultError.invalid("CSV 引号格式无效。") }; field.append(c) }
            i += 1
        }
        guard !quoted else { throw VaultError.invalid("CSV 包含未闭合的引号。") }
        row.append(field); if row.contains(where: { !$0.isEmpty }) { rows.append(row) }
        return rows
    }
    public static func load(_ text: String) throws -> ImportResult {
        let table = try parse(text)
        guard let header = table.first else { throw VaultError.invalid("CSV 是空文件。") }
        let names = header.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        func index(_ aliases: [String]) -> Int? { names.firstIndex { aliases.contains($0) } }
        guard let p = index(["password", "密码"]), let u = index(["username", "account", "账号", "用户名"]) else { throw VaultError.invalid("未识别账号和密码列。支持 Chrome、Edge 和旧版中文 CSV。") }
        let t = index(["name", "title", "名称", "网站"]), w = index(["url", "website", "网址"]), n = index(["note", "notes", "备注"])
        var result = ImportResult()
        for (i, row) in table.dropFirst().enumerated() {
            guard row.count == header.count else { result.warnings.append("第 \(i+2) 行列数不符，未导入。"); continue }
            func get(_ idx: Int?) -> String { idx.map { row[$0] } ?? "" }
            let url = get(w)
            let title = get(t).isEmpty ? (URL(string: url)?.host ?? "未命名账号") : get(t)
            result.rows.append(ImportRow(entry: Entry(title: title, username: row[u], url: url, note: get(n)), password: row[p]))
        }
        return result
    }
    public static func export(_ rows: [ImportRow]) -> String {
        func escape(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        return "\u{FEFF}name,url,username,password,note\r\n" + rows.map { [$0.entry.title,$0.entry.url,$0.entry.username,$0.password,$0.entry.note].map(escape).joined(separator: ",") }.joined(separator: "\r\n")
    }
}
public enum Legacy {
    public enum Format: String, CaseIterable { case python = "Python 旧版", swift = "Swift 雏形" }
    public static func decrypt(_ text: String, key: String, format: Format) throws -> String {
        let input = Data((key.trimmingCharacters(in: .whitespacesAndNewlines) + "nerkeler").utf8)
        let mixed = String(Insecure.MD5.hash(data: input).map { String(format: "%02x", $0) }.joined().prefix(24))
        guard let encrypted = Data(base64Encoded: text) else { throw VaultError.authentication }
        if format == .swift {
            let key = SymmetricKey(data: SHA256.hash(data: Data(mixed.utf8)))
            do {
                let plain = try AES.GCM.open(AES.GCM.SealedBox(combined: encrypted), using: key)
                guard let value = String(data: plain, encoding: .utf8) else { throw VaultError.authentication }; return value
            } catch { throw VaultError.authentication }
        }
        let keyData = Data(mixed.utf8) + Data(repeating: 0, count: 8)
        guard !encrypted.isEmpty, encrypted.count % 16 == 0 else { throw VaultError.authentication }
        var output = [UInt8](repeating: 0, count: encrypted.count + 16), count = 0
        let capacity = output.count
        let status = keyData.withUnsafeBytes { k in encrypted.withUnsafeBytes { d in
            CCCrypt(CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionECBMode), k.baseAddress, keyData.count, nil, d.baseAddress, encrypted.count, &output, capacity, &count)
        }}
        guard status == kCCSuccess else { throw VaultError.authentication }
        var data = Data(output.prefix(count)); while data.last == 0 { data.removeLast() }
        guard let string = String(data: data, encoding: .utf8) else { throw VaultError.authentication }; return string
    }
    public static func load(database: URL, key: String, format: Format) throws -> ImportResult {
        var db: OpaquePointer?
        guard sqlite3_open_v2(database.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { if let db { sqlite3_close(db) }; throw VaultError.invalid("无法只读打开旧数据库。") }
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        let sql = "SELECT web_name, account, password, url, note, create_time, update_time, state FROM account ORDER BY CASE WHEN state=1 THEN 0 ELSE 1 END, order_index"
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { throw VaultError.invalid("不是支持的旧版账号数据库。") }
        defer { sqlite3_finalize(statement) }
        var result = ImportResult(), rc: Int32 = SQLITE_ROW
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = TimeZone(secondsFromGMT: 0); formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        while true {
            rc = sqlite3_step(statement); if rc != SQLITE_ROW { break }
            guard result.rows.count < 100000 else { throw VaultError.invalid("旧数据库记录过多。") }
            func string(_ i: Int32) -> String { sqlite3_column_text(statement, i).map { String(cString: $0) } ?? "" }
            let password = try decrypt(string(2), key: key, format: format)
            var entry = Entry(title: string(0), username: string(1), url: string(3), note: string(4))
            entry.created = formatter.date(from: string(5)) ?? Date()
            entry.modified = formatter.date(from: string(6)) ?? entry.created
            entry.deleted = string(7) != "1"
            result.rows.append(ImportRow(entry: entry, password: password))
        }
        guard rc == SQLITE_DONE else { throw VaultError.invalid("读取旧数据库失败，迁移未执行。") }
        if format == .python { result.warnings.append("旧版 ECB 没有认证标签，请核对预览；无法证明旧数据未被修改。") }
        return result
    }
}
