import Foundation
import CryptoKit
import CArgon2
import CommonCrypto
import CSQLite
import VaultCore
extension VaultTests {
    func testOfficialArgonVector() throws {
        var output = [UInt8](repeating:0,count:32)
        let status = "password".withCString { p in "somesalt".withCString { s in argon2id_hash_raw(2,65536,1,p,8,s,8,&output,32) } }
        XCTAssertEqual(status,0)
        XCTAssertEqual(output.map { String(format:"%02x",$0) }.joined(),"09316115d5cf24ed5a15a31a3ba326e5cf32edc24702987c02b6566f61913cf7")
    }
    func testKeyRotation() throws {
        let v = try make(); try v.upsert(Entry(title:"rotate",username:"u"),password:"secret")
        let oldKey = try v.deviceKey()
        try v.rotateDataKey(newPassword:"rotated master phrase 789")
        XCTAssertFalse(try v.deviceKey() == oldKey)
        let reopened = try Vault.read(v.location)
        XCTAssertThrowsError(try reopened.unlockWithKey(oldKey))
        try reopened.unlock("rotated master phrase 789")
        XCTAssertEqual(try reopened.secret(for:reopened.entries[0]).password,"secret")
    }
    func testStaleWritesAndPermissions() throws {
        let v = try make(); let second = try Vault.read(v.location); try second.unlock(pass)
        try v.upsert(Entry(title:"new",username:"u"),password:"p")
        XCTAssertThrowsError(try second.upsert(Entry(title:"stale",username:"u"),password:"p"))
        XCTAssertEqual(second.entries.count,0)
        let attrs = try FileManager.default.attributesOfItem(atPath:v.location.path)
        XCTAssertEqual((attrs[.posixPermissions] as? NSNumber)?.intValue,0o600)
        let data = try Data(contentsOf:v.location); let truncated = location(); try Vault.atomicWrite(data.prefix(20),to:truncated)
        XCTAssertThrowsError(try Vault.read(truncated))
    }
    func testImportAndRestoreHistory() throws {
        let v = try make(); let e = Entry(title:"duplicate",username:"same",url:"https://example.com")
        try v.importRows([ImportRow(entry:e,password:"one"),ImportRow(entry:e,password:"two")],skipDuplicates:true)
        XCTAssertEqual(v.entries.count,1)
        try v.upsert(v.entries[0],password:"changed")
        var deleted = v.entries[0]; deleted.deleted = true; try v.updateMetadata(deleted)
        let target = try make(); try target.restoreContents(from:v)
        XCTAssertEqual(target.entries.count,1); XCTAssertTrue(target.entries[0].deleted)
        XCTAssertEqual(try target.secret(for:target.entries[0]).history,["one"])
        XCTAssertFalse(target.entries[0].id == v.entries[0].id)
        let oversized = Entry(title: String(repeating: "a", count: 513), username: "u")
        XCTAssertThrowsError(try v.importRows([ImportRow(entry: oversized, password: "p")], skipDuplicates: false))
        let orderVault = try make()
        let a = Entry(title: "A", username: "a"), mid = Entry(title: "Mid", username: "m"), b = Entry(title: "B", username: "b")
        try orderVault.upsert(a, password: "1"); try orderVault.upsert(mid, password: "2"); try orderVault.upsert(b, password: "3")
        var delMid = orderVault.entries[1]; delMid.deleted = true; try orderVault.updateMetadata(delMid)
        try orderVault.move(b.id, by: -1)
        XCTAssertEqual(orderVault.entries.filter { !$0.deleted }.map(\.id), [b.id, a.id])
        try orderVault.updateProfile(name: "工作身份", profile: VaultProfile(subtitle: "主力工作库", symbol: "briefcase.fill", colorIndex: 2, avatar: nil))
        let reopenedProfile = try Vault.read(orderVault.location)
        try reopenedProfile.unlock(pass)
        XCTAssertEqual(reopenedProfile.name, "工作身份")
        XCTAssertEqual(reopenedProfile.profile.subtitle, "主力工作库")
        XCTAssertEqual(reopenedProfile.profile.symbol, "briefcase.fill")
        XCTAssertEqual(reopenedProfile.profile.colorIndex, 2)
    }
    func testURLAndDAVValidation() throws {
        XCTAssertTrue(Site.matches("example.com/login","https://example.com"))
        XCTAssertTrue(Site.matches("HTTPS://Example.COM/login","https://example.com"))
        for bad in ["https://example.com.evil.test","https://evil-example.com","http://example.com","https://example.com:444","https://sub.example.com","https://example.com@evil.test"] { XCTAssertFalse(Site.matches("https://example.com",bad)) }
        XCTAssertFalse(WebDAV.validName("../account-x.accountbackup")); XCTAssertTrue(WebDAV.validName("account-123.accountbackup"))
        var config = DAVConfig(); config.endpoint = "HTTPS://example.com"; _ = try config.directory()
        config.endpoint = "http://example.com"; XCTAssertThrowsError(try config.directory())
        config.endpoint = "https://example.com"; config.folder = "../x"; XCTAssertThrowsError(try config.directory())
        XCTAssertThrowsError(try Site.publicHTTPS(URL(string:"https://127.0.0.1")!))
        XCTAssertThrowsError(try Site.publicHTTPS(URL(string:"https://[::1]")!))
        XCTAssertEqual(IconDiscovery.rootDomain(of: "login.accounts.example.com"), "example.com")
        XCTAssertEqual(IconDiscovery.rootDomain(of: "auth.service.example.com.cn"), "example.com.cn")
        XCTAssertTrue(IconDiscovery.rootDomain(of: "example.com") == nil)
        let base = URL(string: "https://github.com/")!
        let html = """
        <link rel="icon" type="image/svg+xml" href="https://github.githubassets.com/favicons/favicon.svg">
        <link rel="apple-touch-icon" href="/apple-touch-icon.png">
        <link rel="shortcut icon" href="https://cdn.example.com/fav.png">
        """
        let extracted = IconDiscovery.extractHTMLCandidates(html: html, base: base)
        XCTAssertEqual(extracted.first?.absoluteString, "https://github.com/apple-touch-icon.png")
        XCTAssertEqual(extracted.count, 3)
    }
    func testLegacyPythonAndSwift() throws {
        let key = "fixture-key-not-real"
        let md5 = Insecure.MD5.hash(data:Data((key+"nerkeler").utf8)).map { String(format:"%02x",$0) }.joined()
        let mixed = String(md5.prefix(24))
        let paddedKey = Data(mixed.utf8)+Data(repeating:0,count:8)
        let plaintext = "legacy-test-123"
        var bytes = Data(plaintext.utf8); bytes.append(Data(repeating:0,count:16-bytes.count%16))
        var encrypted = [UInt8](repeating:0,count:bytes.count+16), count = 0
        let capacity = encrypted.count
        let rc = paddedKey.withUnsafeBytes { k in bytes.withUnsafeBytes { p in CCCrypt(CCOperation(kCCEncrypt),CCAlgorithm(kCCAlgorithmAES),CCOptions(kCCOptionECBMode),k.baseAddress,paddedKey.count,nil,p.baseAddress,bytes.count,&encrypted,capacity,&count) } }
        XCTAssertEqual(Int(rc),kCCSuccess)
        let ciphertext = Data(encrypted.prefix(count)).base64EncodedString()
        XCTAssertEqual(try Legacy.decrypt(ciphertext,key:key,format:.python),plaintext)
        let swiftKey = SymmetricKey(data:SHA256.hash(data:Data(mixed.utf8)))
        let swiftEncrypted = try AES.GCM.seal(Data("中文密码 🔑".utf8),using:swiftKey).combined!.base64EncodedString()
        XCTAssertEqual(try Legacy.decrypt(swiftEncrypted,key:key,format:.swift),"中文密码 🔑")
        XCTAssertThrowsError(try Legacy.decrypt(swiftEncrypted,key:"wrong",format:.swift))
        let url = location(); try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
        var db:OpaquePointer?; XCTAssertEqual(sqlite3_open(url.path,&db),SQLITE_OK)
        let sql = "CREATE TABLE account(web_name TEXT, account TEXT, password TEXT, url TEXT, note TEXT, create_time TEXT, update_time TEXT, state INTEGER, order_index INTEGER); INSERT INTO account VALUES('Test','user','\(ciphertext)','https://example.com','note','2020-01-01 00:00:00','2020-01-02 00:00:00',1,1);"
        XCTAssertEqual(sqlite3_exec(db,sql,nil,nil,nil),SQLITE_OK); sqlite3_close(db)
        let before = try Data(contentsOf:url)
        let rows = try Legacy.load(database:url,key:key,format:.python).rows
        XCTAssertEqual(rows.count,1); XCTAssertEqual(rows[0].password,plaintext)
        XCTAssertEqual(try Data(contentsOf:url),before)
        XCTAssertEqual(rows[0].entry.created.timeIntervalSince1970,1577836800)
    }
}
