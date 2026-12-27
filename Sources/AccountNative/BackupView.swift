import SwiftUI
import VaultCore

struct BackupView: View {
    @EnvironmentObject var model: AppModel
    @State var backupPass = ""
    @State var confirm = ""
    @State var appPass = ""
    @State var working = false
    @State var message = ""
    @State var remote: [RemoteBackup] = []
    @State var clean = false
    var body: some View {
        SheetFrame(title:"手动备份") {
            Text("备份在本机加密。只有点击上传时才连接网盘，没有自动同步。").foregroundStyle(.secondary)
            Form {
                PeekSecureField(title:"备份口令（至少 8 位，含字母和数字）",text:$backupPass)
                PeekSecureField(title:"确认备份口令",text:$confirm)
            }.textFieldStyle(.roundedBorder)
            HStack { Button("保存加密备份到本地…") { localBackup() }.disabled(!ready); Button("恢复本地备份…") { model.restore() } }
            Divider()
            Text("坚果云 / WebDAV").font(.headline)
            Form {
                TextField("服务器",text:$model.dav.endpoint)
                TextField("账号",text:$model.dav.username)
                PeekSecureField(title:"第三方应用密码（本次使用）",text:$appPass)
                TextField("专用目录",text:$model.dav.folder)
                Stepper("保留最近 \(model.dav.keep) 个版本",value:$model.dav.keep,in:1...100)
            }.textFieldStyle(.roundedBorder)
            Toggle("上传校验成功后，清理此目录超出保留数的 Account 备份",isOn:$clean)
            Text("每个身份请使用独立目录。应用密码与备份口令不会写入配置；请另行妥善保存。").font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("保存配置") { model.saveConfig() }
                Button("测试连接") { task { try await client.test(); message = "连接成功，可手动上传。" } }
                Button("查看远程版本") { task { remote = try await client.list(); message = "找到 \(remote.count) 个版本。" } }
                Spacer()
                Button("加密并上传") { upload() }.buttonStyle(.borderedProminent).disabled(!ready || appPass.isEmpty)
            }
            if !remote.isEmpty {
                List(remote) { item in HStack { Text(item.name).font(.caption).lineLimit(1); Spacer(); Button("下载恢复") { task { let data = try await client.download(item.name); let dir = model.root.appendingPathComponent("Downloads"); let file = dir.appendingPathComponent(item.name); try Vault.atomicWrite(data,to:file); model.restore(file) } } } }.frame(height:100)
            }
            if working { ProgressView("正在处理，请勿关闭…") }
            if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.secondary).textSelection(.enabled) }
        }.disabled(working).interactiveDismissDisabled(working).onDisappear { backupPass = ""; confirm = ""; appPass = "" }
    }
    var ready: Bool { Vault.passphraseIssue(backupPass) == nil && backupPass == confirm && !working }
    var client: WebDAV { WebDAV(config:model.dav,password:appPass) }
    func name() -> String { "\(prefix)\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString).accountbackup" }
    var prefix: String { "account-\(model.vault?.envelope.id.uuidString ?? "unknown")-" }
    func localBackup() {
        let p = NSSavePanel(); p.nameFieldStringValue = name()
        guard p.runModal() == .OK, let url = p.url, let vault = model.vault else { return }
        let pass = backupPass
        model.run({ try vault.backup(password:pass) }, done: { data in
            model.perform { try Vault.atomicWrite(data,to:url); model.lastBackup = Date() }
            message = "加密备份已保存。请用恢复流程验证口令，并单独保存口令。"
        })
    }
    func upload() {
        task {
            guard let vault = model.vault else { throw VaultError.locked }
            let pass = backupPass
            let data = try await Task.detached { try vault.backup(password:pass) }.value
            let service = client
            let backupPrefix = prefix
            try await service.upload(data,name:name()); model.lastBackup = Date(); message = "上传并下载校验成功。"
            if clean { try await service.prune(prefix:backupPrefix); message += "已按配置清理旧版本。" }
            remote = try await service.list()
        }
    }
    func task(_ operation: @escaping () async throws -> Void) {
        guard !working else { return }; working = true
        Task { defer { working = false }; do { try await operation() } catch { message = error.localizedDescription } }
    }
}
