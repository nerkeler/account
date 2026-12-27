import AppKit
import Foundation
import VaultCore
import Darwin
import Security

final class BridgeServer: @unchecked Sendable {
    weak var model: AppModel?
    private var descriptor: Int32 = -1
    private var lockFd: Int32 = -1
    private var path = ""
    private var nonces: [String:Date] = [:]
    init(model:AppModel) { self.model = model }
    func stop() {
        if descriptor >= 0 { close(descriptor); descriptor = -1 }
        if !path.isEmpty { unlink(path) }
        if lockFd >= 0 { flock(lockFd, LOCK_UN); close(lockFd); lockFd = -1 }
    }
    deinit { stop() }
    @MainActor func start() {
        guard let model else { return }
        signal(SIGPIPE,SIG_IGN)
        path = model.root.appendingPathComponent("bridge.sock").path
        guard path.utf8.count < 104 else { return }
        // Exclusive flock prevents another application instance from replacing the socket.
        let lock = open(model.root.appendingPathComponent("bridge.lock").path,O_CREAT | O_RDWR,0o600)
        guard lock >= 0, flock(lock,LOCK_EX | LOCK_NB) == 0 else { if lock >= 0 { close(lock) }; return }
        lockFd = lock
        descriptor = socket(AF_UNIX,SOCK_STREAM,0)
        guard descriptor >= 0 else { stop(); return }
        unlink(path)
        var addr = sockaddr_un(); addr.sun_family = sa_family_t(AF_UNIX); addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        withUnsafeMutableBytes(of:&addr.sun_path) { bytes in bytes.copyBytes(from:Array(path.utf8)+[0]) }
        let result = withUnsafePointer(to:&addr) { $0.withMemoryRebound(to:sockaddr.self,capacity:1) { bind(descriptor,$0,socklen_t(MemoryLayout<sockaddr_un>.size)) } }
        guard result == 0 else { stop(); return }
        chmod(path,0o600); listen(descriptor,4)
        let server = descriptor
        DispatchQueue.global(qos:.utility).async { [weak self] in
            while true {
                let client = accept(server,nil,nil); if client < 0 { break }
                self?.handle(client); close(client)
            }
        }
    }
    private func handle(_ fd:Int32) {
        var uid: uid_t = 0, gid: gid_t = 0
        guard getpeereid(fd,&uid,&gid) == 0, uid == getuid() else { return }
        var pid: pid_t = 0, size = socklen_t(MemoryLayout<pid_t>.size)
        guard getsockopt(fd,SOL_LOCAL,LOCAL_PEERPID,&pid,&size) == 0, trustedHelper(pid) else { return }
        var timeout = timeval(tv_sec:10,tv_usec:0)
        setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&timeout,socklen_t(MemoryLayout<timeval>.size))
        var data = Data(), byte: UInt8 = 0
        while data.count < 65536 {
            guard read(fd,&byte,1) == 1 else { return }; if byte == 10 { break }; data.append(byte)
        }
        guard let request = try? JSONSerialization.jsonObject(with:data) as? [String:Any], let origin = request["url"] as? String, let nonce = request["nonce"] as? String, UUID(uuidString:nonce) != nil, let timestamp = request["time"] as? Double, abs(Date().timeIntervalSince1970-timestamp) < 30 else { respond(fd,["error":"无效或过期的请求"]); return }
        nonces = nonces.filter { Date().timeIntervalSince($0.value) < 120 }
        guard nonces[nonce] == nil else { respond(fd,["error":"重复请求已拒绝"]); return }
        nonces[nonce] = Date()
        let semaphore = DispatchSemaphore(value:0)
        var response: [String:Any] = ["error":"未授权"]
        Task { @MainActor [weak self] in
            defer { semaphore.signal() }
            guard let model = self?.model, model.enableBridge, model.unlocked else { response = ["error":"请打开并解锁密码库，在设置中允许浏览器填充。"]; return }
            let matches = model.entries.filter { !$0.deleted && Site.matches($0.url,origin) }
            guard !matches.isEmpty else { response = ["error":"当前身份没有与此 HTTPS 域名精确匹配的账号。"]; return }
            let parsed = Site.url(origin); let display: String
            if let parsed, let host = parsed.host { display = (parsed.port != nil && parsed.port != 443) ? "\(host):\(parsed.port!)" : host } else { display = "" }
            NSApp.activate(ignoringOtherApps:true)
            let alert = NSAlert(); alert.messageText = "允许浏览器填充？"; alert.informativeText = "网站：\(display)\n身份：\(model.vault?.name ?? "")\n只发送你选择的一条账号，不会自动提交。"
            let picker = NSPopUpButton(frame:NSRect(x:0,y:0,width:350,height:28)); picker.addItems(withTitles:matches.map { "\($0.title) · \($0.username)" }); alert.accessoryView = picker
            alert.addButton(withTitle:"允许本次填充"); alert.addButton(withTitle:"拒绝")
            guard alert.runModal() == .alertFirstButtonReturn, Date().timeIntervalSince1970 - timestamp < 85, model.unlocked, matches.indices.contains(picker.indexOfSelectedItem) else { return }
            let entry = matches[picker.indexOfSelectedItem]
            guard let current = model.entries.first(where:{ $0.id == entry.id && !$0.deleted }), Site.matches(current.url,origin), let password = try? model.password(current) else { return }
            response = ["username":current.username,"password":password,"nonce":nonce,"url":origin]
        }
        semaphore.wait()
        respond(fd,response)
    }
    private func trustedHelper(_ pid:pid_t) -> Bool {
        var buffer = [CChar](repeating:0,count:4096)
        guard proc_pidpath(pid,&buffer,UInt32(buffer.count)) > 0 else { return false }
        let expected = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/AccountBridge").path
        guard String(cString:buffer) == expected else { return false }
        var code: SecCode?
        guard SecCodeCopyGuestWithAttributes(nil,[kSecGuestAttributePid as String:pid] as CFDictionary,[],&code) == errSecSuccess, let code else { return false }
        return SecCodeCheckValidity(code,SecCSFlags(rawValue:kSecCSStrictValidate),nil) == errSecSuccess
    }
    private func respond(_ fd:Int32,_ object:[String:Any]) {
        guard var data = try? JSONSerialization.data(withJSONObject:object) else { return }; data.append(10)
        var sent = 0
        data.withUnsafeBytes { bytes in
            while sent < data.count { let n = write(fd,bytes.baseAddress!.advanced(by:sent),data.count-sent); if n <= 0 { break }; sent += n }
        }
    }
}
