import SwiftUI
import LocalAuthentication
import ApplicationServices
import CryptoKit
import VaultCore

@MainActor enum IntegrationSetup {
    static let browsers = ["Chrome", "Edge"]
    static func browserPath(_ browser: String) -> String { browser == "Edge" ? "/Applications/Microsoft Edge.app" : "/Applications/Google Chrome.app" }
    static func extensionID(_ source: URL) throws -> String {
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf:source.appendingPathComponent("manifest.json"))) as? [String:Any]
        guard let string = object?["key"] as? String, let key = Data(base64Encoded:string) else { throw VaultError.invalid("扩展公钥缺失，请重新构建应用。") }
        return SHA256.hash(data:key).prefix(16).flatMap { byte in [Character(UnicodeScalar(97 + Int(byte >> 4))!), Character(UnicodeScalar(97 + Int(byte & 15))!)] }.map(String.init).joined()
    }
    static func install(_ browser:String,root:URL) throws -> URL {
        let app = Bundle.main.bundleURL
        guard app.pathExtension == "app", let resources = Bundle.main.resourceURL else { throw VaultError.invalid("请从已打包的 .app 打开，不能从裸可执行文件注册。") }
        let source = resources.appendingPathComponent("BrowserExtension")
        let id = try extensionID(source)
        let destination = root.appendingPathComponent("BrowserExtension",isDirectory:true)
        try FileManager.default.createDirectory(at:destination,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        for name in ["manifest.json","background.js","popup.html","popup.js","popup.css"] {
            try Vault.atomicWrite(Data(contentsOf:source.appendingPathComponent(name)),to:destination.appendingPathComponent(name))
        }
        let host = app.appendingPathComponent("Contents/MacOS/AccountBridge")
        guard FileManager.default.isExecutableFile(atPath:host.path) else { throw VaultError.invalid("原生通信程序缺失。") }
        let folder = browser == "Edge" ? "Microsoft Edge" : "Google/Chrome"
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/\(folder)/NativeMessagingHosts/com.nerkeler.account_native.json")
        let manifest: [String:Any] = ["name":"com.nerkeler.account_native","description":"Account Native local credential bridge","path":host.path,"type":"stdio","allowed_origins":["chrome-extension://\(id)/"]]
        try Vault.atomicWrite(JSONSerialization.data(withJSONObject:manifest,options:[.prettyPrinted,.sortedKeys]),to:url)
        return destination
    }
    static func openBrowser(_ browser:String) {
        let app = URL(fileURLWithPath:browserPath(browser))
        let url = URL(string:browser == "Edge" ? "edge://extensions/" : "chrome://extensions/")!
        NSWorkspace.shared.open([url],withApplicationAt:app,configuration:NSWorkspace.OpenConfiguration())
    }
    static func accessibilitySettings() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(url) }
    }
    static func diagnostic() -> String {
        let account = UUID().uuidString
        var error: Unmanaged<CFError>?
        guard let access = SecAccessControlCreateWithFlags(nil,kSecAttrAccessibleWhenUnlockedThisDeviceOnly,.biometryCurrentSet,&error) else { return "AccessControl creation failed" }
        let base: [String:Any] = [kSecClass as String:kSecClassGenericPassword,kSecUseDataProtectionKeychain as String:true,kSecAttrService as String:"com.nerkeler.account-native.diagnostic",kSecAttrAccount as String:account]
        var add = base; add[kSecValueData as String] = Data(repeating:0x42,count:32); add[kSecAttrAccessControl as String] = access
        let status = SecItemAdd(add as CFDictionary,nil)
        if status == errSecSuccess { SecItemDelete(base as CFDictionary) }
        return "\(biometricStatus())\nData Protection Keychain add status: \(status)\nAccessibility for Account Native: \(AXIsProcessTrusted())"
    }
    static func biometricStatus() -> String {
        let context = LAContext(); var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,error:&error) { return context.biometryType == .touchID ? "此设备支持 Touch ID，已具备生物识别条件" : "设备生物识别可用" }
        return "暂不可用：\(error?.localizedDescription ?? "请检查系统 Touch ID 设置")"
    }
}
struct IntegrationView: View {
    @EnvironmentObject var model: AppModel
    @State private var biometric = ""
    @State private var trusted = false
    @State private var touchEnabled = false
    @State private var message = ""
    @State private var selectedBrowser = "Chrome"
    var body: some View {
        SheetFrame(title: "连接与权限", icon: "puzzlepiece.extension.fill", subtitle: "Touch ID、系统辅助功能与 Chrome / Edge 扩展", idealHeight: 620) {
            ElevatedCard(padding: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("Touch ID 快捷解锁", systemImage: "touchid").font(.headline)
                        Spacer()
                        Text(touchEnabled ? "已启用" : "未启用")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background((touchEnabled ? Theme.accent : Color.secondary).opacity(0.14), in: Capsule())
                            .foregroundStyle(touchEnabled ? Theme.accent : .secondary)
                    }
                    Text(biometric).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Text("先用主密码解锁，再启用并验证指纹；成功后锁定一次，用 Touch ID 重新打开。").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Button("启用并验证 Touch ID") {
                        model.enableTouchID { message = "Touch ID 已启用并验证。请锁定一次，再用指纹解锁测试。" }
                    }
                    .buttonStyle(SecondaryPillButtonStyle(compact: true))
                    .disabled(model.busy || model.vault == nil)
                }
            }

            ElevatedCard(padding: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("日常 App 辅助填充", systemImage: "keyboard").font(.headline)
                        Spacer()
                        Text(trusted ? "已授权" : "未授权")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background((trusted ? Theme.accent : Color.orange).opacity(0.14), in: Capsule())
                            .foregroundStyle(trusted ? Theme.accent : .orange)
                    }
                    Text("在目标 App 的账号框中按 ⌃⌥Space，选择账号后填充。下一栏必须能识别为安全密码框，不自动提交。").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Button("打开辅助功能设置") { IntegrationSetup.accessibilitySettings() }.buttonStyle(SecondaryPillButtonStyle(compact: true))
                        Button("刷新状态", action: refresh).buttonStyle(SecondaryPillButtonStyle(compact: true))
                    }
                }
            }

            ElevatedCard(padding: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Chrome / Edge 浏览器扩展", systemImage: "puzzlepiece.extension").font(.headline)
                    Text("Chrome 与 Edge 共用同一扩展。分别配置本机通信后，在浏览器开启开发者模式并加载扩展文件夹。").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Picker("浏览器", selection: $selectedBrowser) { ForEach(IntegrationSetup.browsers, id: \.self) { Text($0).tag($0) } }.pickerStyle(.segmented).labelsHidden()
                    HStack(spacing: 8) {
                        Button("配置并显示扩展文件夹") {
                            model.perform {
                                guard FileManager.default.fileExists(atPath: IntegrationSetup.browserPath(selectedBrowser)) else {
                                    throw VaultError.invalid("未检测到 \(selectedBrowser)，请先安装浏览器。")
                                }
                                let directory = try IntegrationSetup.install(selectedBrowser, root: model.root)
                                NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: directory.path)
                                message = "本机通信已配置。扩展目录：\(directory.path)"
                            }
                        }.buttonStyle(PrimaryPillButtonStyle(compact: true))
                        Button("打开扩展管理页") { IntegrationSetup.openBrowser(selectedBrowser) }
                            .buttonStyle(SecondaryPillButtonStyle(compact: true))
                            .disabled(!FileManager.default.fileExists(atPath: IntegrationSetup.browserPath(selectedBrowser)))
                    }
                    Toggle("允许当前会话的浏览器填充请求", isOn: $model.enableBridge).toggleStyle(.switch)
                }
            }

            if !message.isEmpty { Text(message).font(.caption).foregroundStyle(Theme.accent).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
        }
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }
    private func refresh() { biometric = IntegrationSetup.biometricStatus(); trusted = AXIsProcessTrusted(); touchEnabled = model.vault.map { DeviceKey.exists(id:$0.envelope.id.uuidString) } ?? false }
}
