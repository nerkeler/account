import Foundation
import Darwin
signal(SIGPIPE,SIG_IGN)
func exact(_ count:Int) -> Data? {
    var data = Data()
    while data.count < count { let chunk = FileHandle.standardInput.readData(ofLength:count-data.count); if chunk.isEmpty { return nil }; data.append(chunk) }
    return data
}
func reply(_ object:[String:Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject:object) else { return }
    var size = UInt32(data.count).littleEndian
    withUnsafeBytes(of:&size) { FileHandle.standardOutput.write(Data($0)) }; FileHandle.standardOutput.write(data)
}
guard let prefix = exact(4) else { exit(0) }
let count = prefix.enumerated().reduce(UInt32(0)) { $0 | UInt32($1.element) << UInt32($1.offset*8) }
guard count > 0, count <= 65536, let input = exact(Int(count)), (try? JSONSerialization.jsonObject(with:input)) != nil else { reply(["error":"请求长度或格式无效"]); exit(0) }
let defaultRoot = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("AccountNative")
let root = CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--data-dir" ? URL(fileURLWithPath:CommandLine.arguments[2]) : defaultRoot
let path = root.appendingPathComponent("bridge.sock").path
let fd = socket(AF_UNIX,SOCK_STREAM,0)
guard fd >= 0, path.utf8.count < 104 else { if fd >= 0 { close(fd) }; reply(["error":"无法创建本地连接"]); exit(0) }
var address = sockaddr_un(); address.sun_family = sa_family_t(AF_UNIX); address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
withUnsafeMutableBytes(of:&address.sun_path) { $0.copyBytes(from:Array(path.utf8)+[0]) }
let connected = withUnsafePointer(to:&address) { $0.withMemoryRebound(to:sockaddr.self,capacity:1) { connect(fd,$0,socklen_t(MemoryLayout<sockaddr_un>.size)) } }
guard connected == 0 else { close(fd); reply(["error":"请先打开 Account Native 应用"]); exit(0) }
var timeout = timeval(tv_sec:90,tv_usec:0); setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&timeout,socklen_t(MemoryLayout<timeval>.size))
var bytes = input; bytes.append(10)
var sent = 0
bytes.withUnsafeBytes { raw in while sent < bytes.count { let n = write(fd,raw.baseAddress!.advanced(by:sent),bytes.count-sent); if n <= 0 { break }; sent += n } }
var response = Data(), byte:UInt8 = 0
while response.count < 65536 { guard read(fd,&byte,1) == 1 else { break }; if byte == 10 { break }; response.append(byte) }
close(fd)
if let value = try? JSONSerialization.jsonObject(with:response) as? [String:Any] { reply(value) } else { reply(["error":"本机确认超时或连接已关闭"] ) }
