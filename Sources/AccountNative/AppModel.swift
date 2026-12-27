import SwiftUI
import VaultCore
import UniformTypeIdentifiers
import LocalAuthentication
import Security

@MainActor final class AppModel: ObservableObject {
    @Published var vault: Vault?
    @Published var entries: [Entry] = []
    @Published private(set) var filtered: [Entry] = []
    @Published private(set) var activeCount = 0
    @Published private(set) var favoriteCount = 0
    @Published private(set) var trashCount = 0
    private var entryByID: [UUID: Entry] = [:]
    @Published var files: [URL] = []
    @Published var aliases: [String:String] = [:]
    @Published var selectedFile: URL?
    @Published var selected: UUID?
    @Published var query = "" { didSet { if query != oldValue { recomputeFiltered() } } }
    @Published var collection = "全部账号" { didSet { if collection != oldValue { recomputeFiltered() } } }
    @Published var error: String?
    @Published var status = "所有数据仅保存在本机"
    @Published var toast: String?
    @Published var busy = false
    @Published var sheet: Sheet?
    @Published var editing: Entry?
    @Published var imports = ImportResult()
    @Published var dav = DAVConfig()
    @Published var lastBackup: Date?
    @Published var tableMode = false
    @Published var sidebarCollapsed = false
    @Published var profile = VaultProfile()
    @Published var lockMinutes = 5
    @Published var clipboardSeconds = 30
    @Published var quick = false
    @Published var enableBridge = false
    private var lastActivity = Date()
    private var epoch = 0
    private var busyEpoch = 0
    private var timer: Timer?
    private var monitors: [Any] = []
    private var pasteboardChange: Int?
    private var toastTask: Task<Void, Never>?
    let root: URL
    var unlocked: Bool { vault?.isUnlocked == true }
    enum Sheet: String, Identifiable { case create, edit, generator, backup, settings, importer, legacy, changePassword, integrations, profile; var id: String { rawValue } }
    init() {
        if let index = CommandLine.arguments.firstIndex(of: "--data-dir"), CommandLine.arguments.indices.contains(index+1) {
            root = URL(fileURLWithPath: CommandLine.arguments[index+1], isDirectory: true)
        } else { root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("AccountNative", isDirectory: true) }
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if let data = try? Data(contentsOf: root.appendingPathComponent("identity-labels.json")), let names = try? JSONDecoder().decode([String:String].self, from:data) { aliases = names }
        refreshFiles()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in Task { @MainActor in
            guard let self else { return }
            if self.unlocked && Date().timeIntervalSince(self.lastActivity) >= Double(self.lockMinutes * 60) { self.lock() }
        }}
        if let timer { RunLoop.main.add(timer,forMode:.common) } // 打开/保存面板等模态窗口运行在专属 RunLoop mode，.common 保证此时自动锁定仍然触发
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown,.leftMouseDown,.mouseMoved,.scrollWheel], handler: { [weak self] event in
            self?.lastActivity = Date(); return event
        }) { monitors.append(monitor) }
        NotificationCenter.default.addObserver(forName:NSApplication.willTerminateNotification,object:nil,queue:.main) { [weak self] _ in MainActor.assumeIsolated { self?.lock(); Runtime.shared.bridge?.stop() } }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.lock() } }
        DistributedNotificationCenter.default().addObserver(forName: NSNotification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.lock() } }
    }
    var current: Entry? {
        guard let selected, let entry = entryByID[selected] else { return nil }
        return (collection == "回收站" ? entry.deleted : !entry.deleted) ? entry : nil
    }
    private func recomputeCountsAndIndex() {
        var active = 0, fav = 0, trash = 0
        var map: [UUID: Entry] = [:]
        map.reserveCapacity(entries.count)
        for e in entries {
            map[e.id] = e
            if e.deleted { trash += 1 }
            else { active += 1; if e.favorite { fav += 1 } }
        }
        entryByID = map
        activeCount = active
        favoriteCount = fav
        trashCount = trash
        recomputeFiltered()
    }
    private func recomputeFiltered() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let isTrash = collection == "回收站"
        let isFav = collection == "收藏"
        filtered = entries.filter { e in
            (isTrash ? e.deleted : !e.deleted) &&
            (!isFav || e.favorite) &&
            (q.isEmpty ||
             e.title.localizedCaseInsensitiveContains(q) ||
             e.username.localizedCaseInsensitiveContains(q) ||
             e.url.localizedCaseInsensitiveContains(q) ||
             e.tags.localizedCaseInsensitiveContains(q) ||
             e.note.localizedCaseInsensitiveContains(q))
        }
        if let selected, !filtered.contains(where: { $0.id == selected }) {
            self.selected = filtered.first?.id
        } else if selected == nil {
            selected = filtered.first?.id
        }
    }
    func rememberIdentity() {
        guard let v = vault else { return }
        profile = v.profile
        aliases[v.location.lastPathComponent] = v.name
        try? Vault.atomicWrite(JSONEncoder().encode(aliases),to:root.appendingPathComponent("identity-labels.json"))
        let configURL = root.appendingPathComponent("config-\(v.envelope.id).json")
        if let data = try? Data(contentsOf:configURL), let config = try? JSONDecoder().decode(DAVConfig.self,from:data) { dav = config }
        else { dav = DAVConfig(); dav.folder = "AccountNative-" + String(v.envelope.id.uuidString.prefix(8)) }
        let prefs = root.appendingPathComponent("preferences.json")
        if let data = try? Data(contentsOf:prefs), let values = try? JSONDecoder().decode([String:Int].self,from:data) {
            lockMinutes = [1,5,15].contains(values["lock"] ?? 0) ? values["lock"]! : 5
            clipboardSeconds = [15,30,60].contains(values["clipboard"] ?? 0) ? values["clipboard"]! : 30
        }
    }
    func savePreferences() {
        perform { try Vault.atomicWrite(JSONEncoder().encode(["lock":lockMinutes,"clipboard":clipboardSeconds]),to:root.appendingPathComponent("preferences.json")) }
    }
    func refreshFiles() {
        files = ((try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "accountvault" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        if selectedFile == nil || !files.contains(selectedFile!) { selectedFile = files.first }
    }
    func perform(_ block: () throws -> Void) { do { try block() } catch { self.error = error.localizedDescription } }
    func create(name: String, password: String) {
        let trimmed = name.trimmingCharacters(in:.whitespacesAndNewlines)
        if aliases.values.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) { error = "已存在同名密码库，请换一个名称。"; return }
        run { [root] in
            let location = root.appendingPathComponent(UUID().uuidString + ".accountvault")
            return try Vault.create(at: location, name: trimmed, password: password)
        } done: { value in
            self.lock(); self.vault = value; self.selectedFile = value.location; self.refreshFiles(); self.refresh(); self.rememberIdentity(); self.lastActivity = Date(); self.status = "已创建并解锁 · 本地离线"; self.sheet = nil
        }
    }
    func unlock(password: String) {
        guard !busy, let file = selectedFile else { return }
        run { let value = try Vault.read(file); try value.unlock(password); return value } done: { value in
            self.vault = value; self.refresh(); self.rememberIdentity(); self.lastActivity = Date(); self.status = "已解锁 · 本地离线"
        }
    }
    func run<T>(_ block: @escaping () throws -> T, done: @escaping (T) -> Void) {
        guard !busy else { return }; busy = true
        let generation = epoch; busyEpoch = generation
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try block() }
            DispatchQueue.main.async {
                guard self.epoch == generation else { if case .success(let value) = result { (value as? Vault)?.lock() }; if self.busyEpoch == generation { self.busy = false }; return }
                self.busy = false
                switch result { case .success(let value): done(value); case .failure(let e): self.error = e.localizedDescription }
            }
        }
    }
    func saveProfile(name: String, profile newProfile: VaultProfile) {
        perform {
            guard let vault else { throw VaultError.locked }
            try vault.updateProfile(name: name, profile: newProfile)
            self.profile = vault.profile
            rememberIdentity()
            sheet = nil
            notify("身份资料已更新")
        }
    }
    func refresh() {
        entries = vault?.entries ?? []
        recomputeCountsAndIndex()
    }
    func lock() {
        epoch += 1
        vault?.lock(); vault = nil; entries = []; entryByID = [:]; filtered = []; activeCount = 0; favoriteCount = 0; trashCount = 0; selected = nil; query = ""; imports = ImportResult(); editing = nil; sheet = nil; quick = false; profile = VaultProfile()
        if pasteboardChange == NSPasteboard.general.changeCount { NSPasteboard.general.clearContents() }
        pasteboardChange = nil; collection = "全部账号"; enableBridge = false; status = "密码库已锁定"
    }
    func notify(_ text: String) {
        status = text
        withAnimation(Theme.springSnappy) { toast = text }
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if !Task.isCancelled {
                withAnimation(Theme.springSmooth) { if toast == text { toast = nil } }
            }
        }
    }
    func copy(_ text: String) {
        let board = NSPasteboard.general; board.clearContents(); board.setString(text, forType: .string)
        board.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        board.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        let change = board.changeCount; pasteboardChange = change
        notify("已复制，\(clipboardSeconds) 秒后自动清除")
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(clipboardSeconds)) { if board.changeCount == change { board.clearContents() } }
    }
    func password(_ e: Entry) throws -> String { guard let vault else { throw VaultError.locked }; return try vault.secret(for: e).password }
    func edit(_ e: Entry? = nil) { editing = e; sheet = .edit }
    func save(_ e: Entry, password: String) { perform { guard let vault else { throw VaultError.locked }; try vault.upsert(e, password: password); refresh(); selected = e.id; sheet = nil; editing = nil } }
    func toggleFavorite(_ e: Entry) { perform { var value = e; value.favorite.toggle(); try vault?.updateMetadata(value); refresh() } }
    func trash(_ e: Entry) { perform { var value = e; value.deleted.toggle(); try vault?.updateMetadata(value); refresh(); selected = filtered.first?.id } }
    func move(_ e: Entry, by offset: Int) { perform { try vault?.move(e.id, by: offset); refresh() } }
    func pickImport() {
        let p = NSOpenPanel(); p.allowedContentTypes = [.commaSeparatedText, .plainText]; p.allowsMultipleSelection = false
        guard p.runModal() == .OK, let url = p.url else { return }
        perform { imports = try CSV.load(String(contentsOf: url, encoding: .utf8)); sheet = .importer }
    }
    func finishImport(skipDuplicates: Bool) {
        guard let vault, !busy else { return }
        let rows = imports.rows
        run { let previousCount = vault.entries.count; try vault.importRows(rows, skipDuplicates: skipDuplicates); return vault.entries.count - previousCount } done: { added in
            self.status = "已导入 \(added) 条，跳过 \(rows.count - added) 条重复记录"; self.refresh(); self.imports = ImportResult(); self.sheet = nil
        }
    }
    func exportCSV() {
        guard unlocked else { return }
        let alert = NSAlert(); alert.messageText = "导出明文 CSV"; alert.informativeText = "CSV 包含完整账号和密码。仅用于迁移，不适合作为备份。导出前请再次输入主密码。"
        let field = NSSecureTextField(frame: NSRect(x: 0,y: 0,width: 300,height: 24)); alert.accessoryView = field
        alert.addButton(withTitle: "验证并导出"); alert.addButton(withTitle: "取消")
        guard alert.runModal() == .alertFirstButtonReturn, let vault else { return }
        let pass = field.stringValue
        run { let check = try Vault.read(vault.location); try check.unlock(pass); check.lock(); return vault.location } done: { _ in
            self.perform {
                let rows = try self.entries.filter { !$0.deleted }.map { ImportRow(entry: $0, password: try self.password($0)) }
                let p = NSSavePanel(); p.nameFieldStringValue = "accounts.csv"; p.allowedContentTypes = [.commaSeparatedText]
                if p.runModal() == .OK, let url = p.url { try Vault.atomicWrite(Data(CSV.export(rows).utf8), to: url); self.status = "已导出明文 CSV，请妥善处理" }
            }
        }
    }
    func restore() {
        let p = NSOpenPanel(); p.allowsMultipleSelection = false
        guard p.runModal() == .OK, let url = p.url else { return }
        restore(url)
    }
    func restore(_ url: URL) {
        let a = NSAlert(); a.messageText = "恢复为独立密码库"; a.informativeText = "输入备份口令。恢复后的密码库暂用该口令，请在设置中修改。不会覆盖现有密码库。"
        let field = NSSecureTextField(frame: NSRect(x:0,y:0,width:300,height:24)); a.accessoryView = field; a.addButton(withTitle: "恢复"); a.addButton(withTitle: "取消")
        guard a.runModal() == .alertFirstButtonReturn else { return }; let pass = field.stringValue
        run { [root] in
            let source = try Vault.read(url); try source.unlock(pass); defer { source.lock() }
            let target = try Vault.create(at: root.appendingPathComponent(UUID().uuidString + ".accountvault"), name: source.name + " · 恢复", password: pass)
            do { try target.restoreContents(from: source) } catch { try? FileManager.default.removeItem(at: target.location); throw error }
            return target
        } done: { value in self.lock(); self.vault = value; self.selectedFile = value.location; self.refreshFiles(); self.refresh(); self.rememberIdentity(); self.lastActivity = Date(); self.status = "已恢复到新密码库" }
    }
    func saveConfig() { perform { guard let vault else { throw VaultError.locked }; _ = try dav.directory(); try Vault.atomicWrite(JSONEncoder().encode(dav), to: root.appendingPathComponent("config-\(vault.envelope.id).json")); status = "备份配置已保存（不含口令）" } }
    func enableTouchID(then: (() -> Void)? = nil) {
        guard let vault, vault.isUnlocked else { error = VaultError.locked.localizedDescription; return }
        let id = vault.envelope.id.uuidString
        perform {
            let raw = try vault.deviceKey()
            run { try DeviceKey.save(raw,id:id); let verified = try DeviceKey.read(id:id); guard verified == raw else { throw VaultError.authentication }; return id } done: { _ in
                self.status = "Touch ID 已验证。请锁定后再测试指纹解锁。"
                then?()
            }
        }
    }
    func unlockTouchID() {
        guard !busy, let selectedFile else { return }
        run { let v = try Vault.read(selectedFile); try v.unlockWithKey(DeviceKey.read(id: v.envelope.id.uuidString)); return v } done: { v in self.vault = v; self.refresh(); self.rememberIdentity(); self.lastActivity = Date(); self.status = "已解锁 · 本地离线" }
    }
}
enum DeviceKey {
    static func save(_ data: Data, id: String) throws {
        let context = LAContext(); var evaluationError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,error:&evaluationError) else { throw VaultError.invalid(evaluationError?.localizedDescription ?? "Touch ID 不可用，请在系统设置中录入指纹。") }
        var err: Unmanaged<CFError>?
        guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, .biometryCurrentSet, &err) else { throw VaultError.invalid("无法创建 Touch ID 访问控制。") }
        let query: [String: Any] = [kSecClass as String:kSecClassGenericPassword,kSecUseDataProtectionKeychain as String:true,kSecAttrService as String:"com.nerkeler.account-native",kSecAttrAccount as String:id]
        SecItemDelete(query as CFDictionary)
        var add = query; add[kSecValueData as String] = data; add[kSecAttrAccessControl as String] = access
        let result = SecItemAdd(add as CFDictionary, nil)
        guard result == errSecSuccess else {
            if result == errSecMissingEntitlement {
                throw VaultError.invalid("当前为本机临时签名构建，macOS 禁止访问 Data Protection Keychain（-34018）。如需启用 Touch ID，请使用有效 Apple 开发者证书及 Keychain 权限重新签名。")
            }
            throw VaultError.invalid("保存设备密钥失败（\(result)）：\(SecCopyErrorMessageString(result,nil) as String? ?? "请检查应用签名与 Touch ID 设置")")
        }
    }
    static func read(id: String) throws -> Data {
        let context = LAContext(); context.localizedReason = "解锁 Account Native 密码库"
        let query: [String: Any] = [kSecClass as String:kSecClassGenericPassword,kSecUseDataProtectionKeychain as String:true,kSecAttrService as String:"com.nerkeler.account-native",kSecAttrAccount as String:id,kSecReturnData as String:true,kSecUseAuthenticationContext as String:context]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { throw VaultError.invalid("Touch ID 验证未完成（\(status)）：\(SecCopyErrorMessageString(status,nil) as String? ?? "请使用主密码重试")") }; return data
    }
    static func remove(id: String) { SecItemDelete([kSecClass as String:kSecClassGenericPassword,kSecUseDataProtectionKeychain as String:true,kSecAttrService as String:"com.nerkeler.account-native",kSecAttrAccount as String:id] as CFDictionary) }
    static func exists(id: String) -> Bool {
        var result: CFTypeRef?
        return SecItemCopyMatching([kSecClass as String:kSecClassGenericPassword,kSecUseDataProtectionKeychain as String:true,kSecAttrService as String:"com.nerkeler.account-native",kSecAttrAccount as String:id,kSecMatchLimit as String:kSecMatchLimitOne] as CFDictionary, &result) == errSecSuccess
    }
}
