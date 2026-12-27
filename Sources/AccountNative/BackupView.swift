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
        SheetFrame(title: "手动加密备份", icon: "externaldrive.badge.timemachine", subtitle: "独立口令本地加密 · 仅主动操作时联网") {
            ElevatedCard(padding: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    Label("本地加密备份", systemImage: "internaldrive.fill").font(.headline)
                    Form {
                        PeekSecureField(title: "备份口令（至少 8 位，含字母和数字）", text: $backupPass)
                        PeekSecureField(title: "确认备份口令", text: $confirm)
                    }.textFieldStyle(.roundedBorder)
                    if !backupPass.isEmpty { StrengthMeterView(password: backupPass) }
                    HStack(spacing: 10) {
                        Button { localBackup() } label: { Label("保存到本地…", systemImage: "square.and.arrow.down") }
                            .buttonStyle(PrimaryPillButtonStyle(compact: true))
                            .disabled(!ready)
                        Button { model.restore() } label: { Label("从本地恢复…", systemImage: "arrow.counterclockwise") }
                            .buttonStyle(SecondaryPillButtonStyle(compact: true))
                    }
                }
            }

            ElevatedCard(padding: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    Label("坚果云 / WebDAV", systemImage: "icloud.and.arrow.up.fill").font(.headline)
                    Form {
                        TextField("服务器", text: $model.dav.endpoint)
                        TextField("账号", text: $model.dav.username)
                        PeekSecureField(title: "第三方应用密码（本次使用）", text: $appPass)
                        TextField("专用目录", text: $model.dav.folder)
                        Stepper("保留最近 \(model.dav.keep) 个版本", value: $model.dav.keep, in: 1...100)
                    }.textFieldStyle(.roundedBorder)

                    Toggle("上传校验成功后，清理此目录超出保留数的旧备份", isOn: $clean)
                    Text("应用密码与备份口令仅用于本次操作，不会写入配置文件。").font(.caption).foregroundStyle(.secondary)

                    HStack(spacing: 8) {
                        Button("保存配置") { model.saveConfig() }.buttonStyle(SecondaryPillButtonStyle(compact: true))
                        Button("测试连接") { task { try await client.test(); message = "连接成功，可手动上传。" } }.buttonStyle(SecondaryPillButtonStyle(compact: true))
                        Button("查看版本") { task { remote = try await client.list(); message = "找到 \(remote.count) 个远程版本。" } }.buttonStyle(SecondaryPillButtonStyle(compact: true))
                        Spacer()
                        Button { upload() } label: { Label("加密并上传", systemImage: "icloud.and.arrow.up") }
                            .buttonStyle(PrimaryPillButtonStyle(compact: true))
                            .disabled(!ready || appPass.isEmpty)
                    }

                    if !remote.isEmpty {
                        Divider()
                        VStack(spacing: 6) {
                            ForEach(remote) { item in
                                HStack {
                                    Text(item.name).font(.caption.monospaced()).lineLimit(1)
                                    Spacer()
                                    Button("下载恢复") {
                                        task {
                                            let data = try await client.download(item.name)
                                            let dir = model.root.appendingPathComponent("Downloads")
                                            let file = dir.appendingPathComponent(item.name)
                                            try Vault.atomicWrite(data, to: file)
                                            model.restore(file)
                                        }
                                    }.buttonStyle(SecondaryPillButtonStyle(compact: true))
                                }
                            }
                        }
                    }
                }
            }

            if working { HStack(spacing: 8) { ProgressView().controlSize(.small); Text("正在处理，请勿关闭…").font(.callout) } }
            if !message.isEmpty { Text(message).font(.caption).foregroundStyle(Theme.accent).textSelection(.enabled) }
        }
        .disabled(working)
        .interactiveDismissDisabled(working)
        .onDisappear { backupPass = ""; confirm = ""; appPass = "" }
    }

    var ready: Bool { Vault.passphraseIssue(backupPass) == nil && backupPass == confirm && !working }
    var client: WebDAV { WebDAV(config: model.dav, password: appPass) }
    func name() -> String { "\(prefix)\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString).accountbackup" }
    var prefix: String { "account-\(model.vault?.envelope.id.uuidString ?? "unknown")-" }

    func localBackup() {
        let p = NSSavePanel(); p.nameFieldStringValue = name()
        guard p.runModal() == .OK, let url = p.url, let vault = model.vault else { return }
        let pass = backupPass
        model.run({ try vault.backup(password: pass) }, done: { data in
            model.perform { try Vault.atomicWrite(data, to: url); model.lastBackup = Date() }
            message = "加密备份已保存。请用恢复流程验证口令，并单独保存口令。"
        })
    }

    func upload() {
        task {
            guard let vault = model.vault else { throw VaultError.locked }
            let pass = backupPass
            let data = try await Task.detached { try vault.backup(password: pass) }.value
            let service = client
            let backupPrefix = prefix
            try await service.upload(data, name: name()); model.lastBackup = Date(); message = "上传并下载校验成功。"
            if clean { try await service.prune(prefix: backupPrefix); message += "已按配置清理旧版本。" }
            remote = try await service.list()
        }
    }

    func task(_ operation: @escaping () async throws -> Void) {
        guard !working else { return }; working = true
        Task { defer { working = false }; do { try await operation() } catch { message = error.localizedDescription } }
    }
}
