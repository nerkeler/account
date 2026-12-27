import AppKit
import Carbon
import VaultCore

@MainActor final class Runtime {
    static let shared = Runtime()
    weak var model: AppModel?
    var started = false
    var target: NSRunningApplication?
    var hotkey: EventHotKeyRef?
    var bridge: BridgeServer?
    func start(_ model: AppModel) {
        guard !started else { return }; started = true; self.model = model
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _,_,_ in
            Task { @MainActor in Runtime.shared.showQuick() }; return noErr
        },1,&type,nil,nil)
        RegisterEventHotKey(UInt32(kVK_Space),UInt32(controlKey | optionKey),EventHotKeyID(signature:0x41434e54,id:1),GetApplicationEventTarget(),0,&hotkey)
        bridge = BridgeServer(model:model); bridge?.start()
        if CommandLine.arguments.contains("--diagnose-integrations") {
            try? IntegrationSetup.diagnostic().write(to:model.root.appendingPathComponent("integration-diagnostic.txt"),atomically:true,encoding:.utf8)
        }
        if CommandLine.arguments.contains("--demo") { loadDemo(model) }
        if CommandLine.arguments.contains("--demo") && CommandLine.arguments.contains("--bridge-ready") { model.enableBridge = true }
        if CommandLine.arguments.contains("--ui-self-test"), CommandLine.arguments.contains("--demo") { runUITests(model) }
        if let index = CommandLine.arguments.firstIndex(of:"--capture-suite"), CommandLine.arguments.indices.contains(index+1), CommandLine.arguments.contains("--demo") {
            let directory = CommandLine.arguments[index+1]
            Task { await captureSuite(directory,model:model) }
        }
        if let index = CommandLine.arguments.firstIndex(of:"--snapshot-suite"), CommandLine.arguments.indices.contains(index+1), CommandLine.arguments.contains("--demo") {
            let directory = CommandLine.arguments[index+1]
            Task { await snapshotSuite(directory, model: model) }
        }
        if let index = CommandLine.arguments.firstIndex(of:"--snapshot"), CommandLine.arguments.indices.contains(index+1) {
            let path = CommandLine.arguments[index+1]
            DispatchQueue.main.asyncAfter(deadline:.now()+3) { self.snapshot(path) }
        }
    }
    func showQuick() {
        target = NSWorkspace.shared.frontmostApplication
        if target?.processIdentifier == ProcessInfo.processInfo.processIdentifier { target = nil }
        NSApp.activate(ignoringOtherApps:true); NSApp.windows.first?.makeKeyAndOrderFront(nil)
        if model?.unlocked == true { model?.quick = true }
    }
    func autoType(entry: Entry,model:AppModel) throws {
        guard let target, !target.isTerminated, target.processIdentifier != ProcessInfo.processInfo.processIdentifier else { throw VaultError.invalid("请先在目标应用中按 ⌃⌥Space 唤起快速查找。") }
        guard AXIsProcessTrusted() else {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
            throw VaultError.invalid("请在系统设置 → 隐私与安全性 → 辅助功能中授权 Account Native，再重试。")
        }
        let alert = NSAlert(); alert.messageText = "填充到 \(target.localizedName ?? "目标应用")？"; alert.informativeText = "将输入账号、Tab、密码。请确认该应用及输入框可信，不会按回车提交。"; alert.addButton(withTitle:"填充"); alert.addButton(withTitle:"取消")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let password = try model.password(entry)
        model.quick = false
        target.activate()
        DispatchQueue.main.asyncAfter(deadline:.now()+0.45) { [weak model] in
            guard model?.unlocked == true, NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier else { return }
            @MainActor func focused() -> AXUIElement? {
                var value: CFTypeRef?
                let app = AXUIElementCreateApplication(target.processIdentifier)
                guard AXUIElementCopyAttributeValue(app,kAXFocusedUIElementAttribute as CFString,&value) == .success, let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
                return (value as! AXUIElement)
            }
            @MainActor func attribute(_ element:AXUIElement,_ name:String) -> String? {
                var value: CFTypeRef?
                guard AXUIElementCopyAttributeValue(element,name as CFString,&value) == .success else { return nil }
                return value as? String
            }
            @MainActor func send(_ value:String,to expected:AXUIElement) -> Bool {
                for scalar in value.unicodeScalars {
                    guard model?.unlocked == true, NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier, let current = focused(), CFEqual(current,expected) else { return false }
                    let units = Array(String(scalar).utf16)
                    let down = CGEvent(keyboardEventSource:nil,virtualKey:0,keyDown:true)
                    units.withUnsafeBufferPointer { down?.keyboardSetUnicodeString(stringLength:units.count,unicodeString:$0.baseAddress!) }
                    down?.post(tap:.cghidEventTap)
                    CGEvent(keyboardEventSource:nil,virtualKey:0,keyDown:false)?.post(tap:.cghidEventTap)
                }; return true
            }
            guard let usernameField = focused(), attribute(usernameField,kAXRoleAttribute) == kAXTextFieldRole, attribute(usernameField,kAXSubroleAttribute) != kAXSecureTextFieldSubrole else {
                model?.error = "目标不是可识别的账号输入框，已停止填充。"; return
            }
            guard send(entry.username,to:usernameField) else { model?.error = "输入焦点已变化，已停止填充。"; return }
            CGEvent(keyboardEventSource:nil,virtualKey:48,keyDown:true)?.post(tap:.cghidEventTap)
            CGEvent(keyboardEventSource:nil,virtualKey:48,keyDown:false)?.post(tap:.cghidEventTap)
            DispatchQueue.main.asyncAfter(deadline:.now()+0.15) {
                guard model?.unlocked == true, NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier else { return }
                guard let passwordField = focused(), attribute(passwordField,kAXSubroleAttribute) == kAXSecureTextFieldSubrole else {
                    model?.error = "下一输入框未标识为安全密码框，未发送密码。"; return
                }
                if !send(password,to:passwordField) { model?.error = "密码框焦点变化，已停止填充。" }
            }
        }
    }
    func loadDemo(_ model:AppModel) {
        // Synthetic data only; explicit demo mode always uses a separate caller-supplied directory.
        guard CommandLine.arguments.contains("--data-dir") else { model.error = "演示模式必须提供隔离的 --data-dir。"; return }
        model.perform {
            let url = model.root.appendingPathComponent("demo.accountvault")
            let v: Vault
            if FileManager.default.fileExists(atPath:url.path) { v = try Vault.read(url); try v.unlock("demo-only passphrase 123") }
            else {
                v = try Vault.create(at:url,name:"个人空间",password:"demo-only passphrase 123")
                if !CommandLine.arguments.contains("--empty") {
                    for (title,user,site,note) in [("GitHub","lin@example.com","https://github.com","个人开发账号。项目凭据与工作身份分开保存。"),("坚果云","lin@example.com","https://www.jianguoyun.com","仅手动上传加密备份，每次上传后验证完整性。"),("Apple","lin@example.com","https://apple.com","个人设备与服务"),("Figma","design@example.com","https://figma.com","设计资料"),("工作邮箱","lin@company.example","https://mail.example.com","演示数据，不是真实账号"),("阅读清单","reader@example.com","https://read.example.com","收藏与阅读") ] {
                        var e = Entry(title:title,username:user,url:site,note:note); e.favorite = title == "GitHub" || title == "坚果云"; e.tags = title == "GitHub" ? "开发, 个人" : "个人"
                        try v.upsert(e,password:Crypto.password())
                    }
                }
            }
            model.vault = v; model.selectedFile = url; model.refreshFiles(); model.refresh(); model.rememberIdentity(); model.status = "演示数据 · 所有数据仅保存在本机"
        }
    }
    func runUITests(_ model:AppModel) {
        model.perform {
            guard let v = model.vault else { throw VaultError.locked }
            let count = model.entries.count
            let e = Entry(title:"UI 自测",username:"test@example.test",url:"https://test.example")
            model.save(e,password:"UI test password 123")
            precondition(model.entries.count == count+1)
            model.query = "UI 自测"; precondition(model.filtered.count == 1)
            let saved = model.filtered[0]
            model.toggleFavorite(saved); model.collection = "收藏"; precondition(model.filtered.count == 1)
            model.trash(model.filtered[0]); precondition(model.filtered.isEmpty)
            model.collection = "回收站"; precondition(model.filtered.count == 1)
            model.trash(model.filtered[0]); model.collection = "全部账号"; precondition(model.filtered.count == 1)
            try v.remove(e.id); model.query = ""; model.refresh(); precondition(model.entries.count == count)
            print("PASS UI model: create, search, favorite, recycle, restore, delete")
            let location = v.location
            model.lock(); precondition(!model.unlocked && model.entries.isEmpty)
            let reopened = try Vault.read(location); try reopened.unlock("demo-only passphrase 123"); model.vault = reopened; model.refresh(); model.rememberIdentity(); model.status = "演示数据 · 本地离线"
            print("PASS UI model: lock clears session, reopen restores entries"); fflush(stdout)
            try "PASS create/search/favorite/recycle/restore/delete/lock/reopen".write(to:model.root.appendingPathComponent("ui-test-result.txt"),atomically:true,encoding:.utf8)
        }
    }
    func captureSuite(_ directory:String,model:AppModel) async {
        try? FileManager.default.createDirectory(atPath:directory,withIntermediateDirectories:true)
        let states = ["main", "table", "backup", "settings", "dark", "locked"]
        for state in states {
            model.sheet = nil; model.tableMode = state == "table"
            if state == "backup" { model.sheet = .backup }
            if state == "settings" { model.sheet = .settings }
            NSApp.appearance = NSAppearance(named:state == "dark" ? .darkAqua : .aqua)
            if state == "locked" { model.lock() }
            NSApp.activate(ignoringOtherApps:true)
            try? await Task.sleep(nanoseconds:1_200_000_000)
            if let window = NSApp.windows.first(where: { $0.isVisible && $0.styleMask.contains(.titled) }) {
                let task = Process(); task.executableURL = URL(fileURLWithPath:"/usr/sbin/screencapture"); task.arguments = ["-x","-l",String(window.windowNumber),URL(fileURLWithPath:directory).appendingPathComponent(state+".png").path]
                do { try task.run(); task.waitUntilExit(); print("CAPTURE \(state): \(task.terminationStatus)") } catch { print("Capture unavailable") }
            }
        }
    }
    func snapshotSuite(_ directory: String, model: AppModel) async {
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let states: [(String, () -> Void)] = [
            ("main", { model.sheet = nil; model.quick = false; model.tableMode = false; NSApp.appearance = NSAppearance(named: .aqua) }),
            ("dark", { model.sheet = nil; model.quick = false; model.tableMode = false; NSApp.appearance = NSAppearance(named: .darkAqua) }),
            ("table", { model.sheet = nil; model.quick = false; model.tableMode = true; NSApp.appearance = NSAppearance(named: .aqua) }),
            ("edit", { model.tableMode = false; model.quick = false; model.editing = model.current; model.sheet = .edit; NSApp.appearance = NSAppearance(named: .aqua) }),
            ("settings", { model.sheet = .settings }),
            ("backup", { model.sheet = .backup }),
            ("integrations", { model.sheet = .integrations }),
            ("generator", { model.sheet = .generator }),
            ("legacy", { model.sheet = .legacy }),
            ("quick", { model.sheet = nil; model.quick = true }),
            ("locked", { model.sheet = nil; model.quick = false; model.lock(); NSApp.appearance = NSAppearance(named: .aqua) })
        ]
        for (name, apply) in states {
            apply()
            try? await Task.sleep(nanoseconds: 650_000_000)
            let target = NSApp.windows.last(where: { $0.isVisible && $0.isSheet && $0.contentView != nil })
                ?? NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil })
            if let view = target?.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep)
                if let data = rep.representation(using: .png, properties: [:]) {
                    try? data.write(to: URL(fileURLWithPath: directory).appendingPathComponent("\(name).png"))
                }
            }
        }
        try? "DONE".write(to: URL(fileURLWithPath: directory).appendingPathComponent("done.txt"), atomically: true, encoding: .utf8)
    }
    func snapshot(_ path:String) {
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil }), let view = window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds) else { return }
        view.cacheDisplay(in:view.bounds,to:rep)
        if let data = rep.representation(using:.png,properties:[:]) { try? data.write(to:URL(fileURLWithPath:path)) }
    }
}
