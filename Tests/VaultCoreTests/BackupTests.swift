import Foundation
import VaultCore
final class FakeDAV {
    var files: [String:Data] = [:]
    var requests: [String] = []
    var corrupt = false
    var failUpload = false
    func send(_ request:URLRequest,_ limit:Int) async throws -> (Data,HTTPURLResponse) {
        let name = request.url!.lastPathComponent
        let method = request.httpMethod!
        requests.append(method)
        XCTAssertEqual(request.value(forHTTPHeaderField:"Authorization"),"Basic " + Data("tester:app-password".utf8).base64EncodedString())
        var status = 200, data = Data()
        switch method {
        case "MKCOL": status = 405
        case "PUT":
            if failUpload { throw VaultError.io("network interrupted") }
            XCTAssertEqual(request.value(forHTTPHeaderField:"If-None-Match"),"*")
            files[name] = request.httpBody; status = 201
        case "GET": data = corrupt ? Data("tampered".utf8) : files[name] ?? Data()
        case "DELETE": files.removeValue(forKey:name); status = 204
        case "PROPFIND":
            status = 207
            data = Data(("<?xml version='1.0'?><d:multistatus xmlns:d='DAV:'>" + files.keys.map { "<d:response><d:href>/dav/backups/\($0)</d:href></d:response>" }.joined() + "</d:multistatus>").utf8)
        default: preconditionFailure("Unexpected method")
        }
        return (data,HTTPURLResponse(url:request.url!,statusCode:status,httpVersion:"HTTP/1.1",headerFields:[:])!)
    }
}
extension VaultTests {
    func testBackupTransport() async throws {
        let server = FakeDAV(); var config = DAVConfig(); config.username = "tester"; config.keep = 1
        let client = WebDAV(config:config,password:"app-password",transport:server.send)
        let v = try make(); try v.upsert(Entry(title:"private",username:"u"),password:"private-password")
        let data = try v.backup(password:"backup passphrase 123")
        try await client.upload(data,name:"account-current-001.accountbackup")
        XCTAssertEqual(server.files.count,1)
        XCTAssertFalse(String(decoding:server.files.values.first!,as:UTF8.self).contains("private-password"))
        server.files["account-other-000.accountbackup"] = data
        try await client.upload(data,name:"account-current-002.accountbackup")
        try await client.prune(prefix:"account-current-")
        XCTAssertTrue(server.files["account-current-001.accountbackup"] == nil)
        XCTAssertTrue(server.files["account-other-000.accountbackup"] != nil)
        let temp = location(); try Vault.atomicWrite(try await client.download("account-current-002.accountbackup"),to:temp)
        let restored = try Vault.read(temp); try restored.unlock("backup passphrase 123"); XCTAssertEqual(restored.entries.count,1)
        server.corrupt = true
        do { try await client.upload(data,name:"account-current-003.accountbackup"); preconditionFailure("must reject mismatch") } catch {}
        XCTAssertTrue(server.files["account-current-002.accountbackup"] != nil)
        server.failUpload = true
        do { try await client.upload(data,name:"account-current-004.accountbackup"); preconditionFailure("must fail on disconnect") } catch {}
        XCTAssertTrue(server.files["account-current-004.accountbackup"] == nil)
        print("PASS WebDAV upload/readback, restore, retention isolation, corruption and interruption (mock transport)")
    }
}
