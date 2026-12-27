import SwiftUI
import VaultCore
import ImageIO

struct SheetFrame<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(.title2.bold())
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 28).padding(.top, 24).padding(.bottom, 14)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) { content }
                    .padding(28)
            }
            .scrollIndicators(.automatic)
        }
        .frame(width: 560)
        .frame(maxHeight: 680)
    }
}
struct CreateView: View {
    @EnvironmentObject var model: AppModel
    @State var name = "个人"
    @State var password = ""
    @State var confirm = ""
    var nameTaken: Bool { model.aliases.values.contains { $0.caseInsensitiveCompare(name.trimmingCharacters(in:.whitespaces)) == .orderedSame } }
    var body: some View {
        SheetFrame(title:"新建独立密码库") {
            Text("为这个身份设置独立主密码。密码丢失后无法通过服务器找回。").foregroundStyle(.secondary)
            Form { TextField("身份名称",text:$name); PeekSecureField(title:"主密码（至少 8 位，含字母和数字）",text:$password); PeekSecureField(title:"确认主密码",text:$confirm) }.textFieldStyle(.roundedBorder)
            if nameTaken { Label("已存在同名密码库，请换一个名称。",systemImage:"exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange) }
            Label("Argon2id · AES-256-GCM · 本机保存",systemImage:"lock.shield").font(.caption).foregroundStyle(.secondary)
            HStack { Spacer(); Button("创建密码库") { model.create(name:name,password:password) }.buttonStyle(.borderedProminent).disabled(name.trimmingCharacters(in:.whitespaces).isEmpty || nameTaken || Vault.passphraseIssue(password) != nil || password != confirm || model.busy) }
        }
    }
}
struct EditView: View {
    @EnvironmentObject var model: AppModel
    @State var item: Entry
    @State var password = ""
    @State var fetching = false
    @State var message = ""
    @State var iconTask: Task<Void,Never>?
    init(entry: Entry?) { _item = State(initialValue:entry ?? Entry(title:"",username:"")) }
    var body: some View {
        SheetFrame(title:model.editing == nil ? "新建账号" : "编辑账号") {
            Form {
                TextField("网站名称",text:$item.title)
                TextField("账号",text:$item.username)
                LabeledContent("密码") {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack { PeekFieldCore(text: $password); Button("生成") { model.perform { password = try Crypto.password() } } }
                        if !password.isEmpty {
                            let info = Theme.strength(password)
                            Text("强度：\(info.label)").font(.caption2).foregroundStyle(info.color)
                        }
                    }
                }
                TextField("官网",text:$item.url,prompt:Text("https://example.com"))
                TextField("标签",text:$item.tags,prompt:Text("用逗号分隔"))
            }.textFieldStyle(.roundedBorder)
            HStack(spacing:12) {
                SiteIcon(entry:item)
                Button(fetching ? "获取中…" : "获取官网图标") { fetchIcon() }.disabled(fetching || Site.url(item.url) == nil)
                Button("本地图片…") { chooseIcon() }
                if item.icon != nil { Button("移除") { item.icon = nil } }
            }
            Text(message.isEmpty ? "仅点击获取时访问官网，不使用第三方图标服务。" : message).font(.caption).foregroundStyle(.secondary)
            VStack(alignment:.leading,spacing:8) { Text("备注").font(.caption).foregroundStyle(.secondary); TextEditor(text:$item.note).font(.body).frame(height:95).padding(5).overlay(RoundedRectangle(cornerRadius:6).stroke(.quaternary)) }
            HStack { Toggle("收藏",isOn:$item.favorite); Spacer(); Button("保存账号") { model.perform { model.save(item,password: password.isEmpty && model.editing != nil ? try model.password(item) : password) } }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(item.title.trimmingCharacters(in:.whitespaces).isEmpty || (model.editing == nil && password.isEmpty) || fetching) }
        }.onAppear { if model.editing != nil { model.perform { password = try model.password(item) } } }.onDisappear { password = ""; iconTask?.cancel() }
    }
    func chooseIcon() {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.png,.jpeg,.image]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        model.perform { let size = try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0; guard size < 2*1024*1024 else { throw VaultError.invalid("图标不能超过 2 MB。") }; item.icon = try normalize(Data(contentsOf:url)) }
    }
    func normalize(_ data:Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData,nil), let props = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any], let width = props[kCGImagePropertyPixelWidth] as? Int, let height = props[kCGImagePropertyPixelHeight] as? Int, width > 0, height > 0, width <= 4096, height <= 4096,
            let image = CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:128] as CFDictionary), let png = NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:]) else { throw VaultError.invalid("不是支持的安全图片格式。") }; return png
    }
    func fetchIcon() {
        guard let site = Site.url(item.url), var components = URLComponents(url:site,resolvingAgainstBaseURL:false) else { return }
        components.path = "/"; components.query = nil; components.fragment = nil
        guard let origin = components.url else { return }
        fetching = true
        iconTask = Task {
            defer { fetching = false }
            do {
                try await Task.detached { try Site.publicHTTPS(origin) }.value
                var candidates = [origin.appendingPathComponent("favicon.ico")]
                let (html,response) = try await HTTP.request(URLRequest(url:origin),limit:512*1024)
                if response.statusCode == 200, let text = String(data:html,encoding:.utf8) {
                    let regex = try NSRegularExpression(pattern:"<link\\b[^>]*>",options:.caseInsensitive)
                    for match in regex.matches(in:text,range:NSRange(text.startIndex...,in:text)) {
                        guard let range = Range(match.range,in:text) else { continue }; let tag = String(text[range])
                        guard tag.range(of:"rel\\s*=\\s*[\"'][^\"']*icon",options:[.regularExpression,.caseInsensitive]) != nil else { continue }
                        let attr = try NSRegularExpression(pattern:"href\\s*=\\s*[\"']([^\"']+)[\"']",options:.caseInsensitive)
                        if let m = attr.firstMatch(in:tag,range:NSRange(tag.startIndex...,in:tag)), let r = Range(m.range(at:1),in:tag), let url = URL(string:String(tag[r]),relativeTo:origin)?.absoluteURL, url.host == origin.host { candidates.insert(url,at:0) }
                    }
                }
                for url in candidates.prefix(4) {
                    try Task.checkCancellation()
                    try await Task.detached { try Site.publicHTTPS(url) }.value
                    let (data,res) = try await HTTP.request(URLRequest(url:url),limit:2*1024*1024)
                    if res.statusCode == 200, let png = try? normalize(data) { item.icon = png; message = "图标已获取，保存账号后加密存储。"; return }
                }
                message = "没有找到可用图标，可选择本地图片。"
            } catch { if Task.isCancelled { return }; message = error.localizedDescription }
        }
    }
}
struct GeneratorView: View {
    @EnvironmentObject var model: AppModel
    @State var value = ""
    @State var length = 20.0
    @State var upper = true
    @State var lower = true
    @State var digits = true
    @State var symbols = true
    var body: some View {
        SheetFrame(title:"密码生成器") {
            Text(value).font(.system(.title3,design:.monospaced)).textSelection(.enabled).frame(maxWidth:.infinity,minHeight:70).padding().background(.quaternary,in:RoundedRectangle(cornerRadius:10))
            HStack { Text("长度 \(Int(length))").monospacedDigit(); Slider(value:$length,in:8...128,step:1) }
            HStack { Toggle("大写",isOn:$upper); Toggle("小写",isOn:$lower); Toggle("数字",isOn:$digits); Toggle("符号",isOn:$symbols) }.toggleStyle(.checkbox)
            Text("使用系统安全随机源，保证所选字符类型出现，并排除部分易混淆字符。").font(.caption).foregroundStyle(.secondary)
            HStack { Button("重新生成",action:generate); Spacer(); Button("复制密码") { model.copy(value) }.buttonStyle(.borderedProminent).disabled(value.isEmpty) }
        }.onAppear(perform:generate).onDisappear { value = "" }
    }
    func generate() { model.perform { value = try Crypto.password(length:Int(length),upper:upper,lower:lower,digits:digits,symbols:symbols) } }
}
struct ImportView: View {
    @EnvironmentObject var model: AppModel
    @State var skip = true
    var body: some View {
        SheetFrame(title:"导入预览") {
            Text("准备导入 \(model.imports.rows.count) 条账号到「\(model.vault?.name ?? "")」。密码不会显示在预览中。").foregroundStyle(.secondary)
            Table(model.imports.rows) { TableColumn("网站") { Text($0.entry.title) }; TableColumn("账号") { Text($0.entry.username) }; TableColumn("网址") { Text($0.entry.url) } }.frame(height:250)
            Toggle("跳过网址和账号完全相同的已有记录",isOn:$skip)
            if !model.imports.warnings.isEmpty { ScrollView { Text(model.imports.warnings.joined(separator:"\n")).font(.caption).foregroundStyle(.orange) }.frame(maxHeight:70) }
            HStack { Text("确认后一次性保存；失败不会部分导入。").font(.caption).foregroundStyle(.secondary); Spacer(); Button("确认导入") { model.finishImport(skipDuplicates:skip) }.buttonStyle(.borderedProminent).disabled(model.imports.rows.isEmpty) }
        }
    }
}
struct LegacyView: View {
    @EnvironmentObject var model: AppModel
    @State var database: URL?
    @State var key = ""
    @State var format = Legacy.Format.python
    var body: some View {
        SheetFrame(title:"迁移旧版数据库") {
            Text("旧文件只读打开。选择 account.db 及对应 aesKey，预览后导入当前密码库。").foregroundStyle(.secondary)
            Picker("旧版格式",selection:$format) { ForEach(Legacy.Format.allCases,id:\.self) { Text($0.rawValue).tag($0) } }
            HStack { Button("选择数据库…") { let p = NSOpenPanel(); if p.runModal() == .OK { database = p.url } }; Text(database?.lastPathComponent ?? "尚未选择").foregroundStyle(.secondary) }
            SecureField("旧版密钥",text:$key).textFieldStyle(.roundedBorder)
            Button("从 aesKey 文件读取…") { let p = NSOpenPanel(); if p.runModal() == .OK, let url = p.url { model.perform { let size = try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0; guard size < 4096 else { throw VaultError.invalid("密钥文件过大。") }; key = try String(contentsOf:url,encoding:.utf8) } } }
            HStack { Spacer(); Button("读取并预览") {
                guard let database else { return }; let keyText = key, legacyFormat = format
                model.run({ try Legacy.load(database:database,key:keyText,format:legacyFormat) }, done: { result in
                    model.imports = result; key = ""; model.sheet = .importer
                })
            }.buttonStyle(.borderedProminent).disabled(database == nil || key.isEmpty || model.busy) }
        }.onDisappear { key = "" }
    }
}
struct ChangePasswordView: View {
    @EnvironmentObject var model: AppModel
    @State var old = ""
    @State var rotate = false
    @State var new = ""
    @State var confirm = ""
    var body: some View {
        SheetFrame(title:"修改主密码") {
            PeekSecureField(title:"当前主密码",text:$old); PeekSecureField(title:"新主密码（至少 8 位，含字母和数字）",text:$new); PeekSecureField(title:"确认新主密码",text:$confirm)
            Toggle("同时轮换数据密钥",isOn:$rotate)
            Text("历史备份仍使用创建时的备份口令。更改主密码不会撤销旧备份。").font(.caption).foregroundStyle(.secondary)
            HStack { Spacer(); Button("保存") {
                guard let v = model.vault else { return }; let location = v.location
                let oldPass = old, newPass = new, shouldRotate = rotate
                model.run({
                    let check = try Vault.read(location); try check.unlock(oldPass); check.lock()
                    if shouldRotate { try v.rotateDataKey(newPassword:newPass); DeviceKey.remove(id:v.envelope.id.uuidString) } else { try v.changePassword(newPass) }
                }, done: { _ in
                    model.sheet = nil; old = ""; new = ""; confirm = ""
                    model.status = shouldRotate ? "主密码与数据密钥已轮换。Touch ID 已停用，请重新启用。" : "主密码已更改"
                })
            }.buttonStyle(.borderedProminent).disabled(old.isEmpty || Vault.passphraseIssue(new) != nil || new != confirm || model.busy) }
        }.textFieldStyle(.roundedBorder)
    }
}
struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @State var health = ""
    var body: some View {
        SheetFrame(title: "设置") {
            VStack(alignment: .leading, spacing: 12) {
                Label("安全与自动锁定", systemImage: "lock.shield").font(.headline)
                Form {
                    Picker("闲置锁定", selection: $model.lockMinutes) { Text("1 分钟").tag(1); Text("5 分钟").tag(5); Text("15 分钟").tag(15) }
                    Picker("剪贴板清理", selection: $model.clipboardSeconds) { Text("15 秒").tag(15); Text("30 秒").tag(30); Text("60 秒").tag(60) }
                }
                HStack(spacing: 8) {
                    Button("修改主密码…") { model.sheet = .changePassword }
                    Button("启用 Touch ID") { model.enableTouchID() }
                    Button("关闭 Touch ID") { if let v = model.vault { DeviceKey.remove(id: v.envelope.id.uuidString); model.status = "已移除设备快捷解锁密钥" } }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.cardBorder))

            VStack(alignment: .leading, spacing: 10) {
                Label("浏览器与系统集成", systemImage: "puzzlepiece.extension").font(.headline)
                Button("连接与权限：Touch ID、辅助功能、浏览器扩展…") { model.sheet = .integrations }
                Toggle("允许 Chrome / Edge 请求填充（每次需在本机确认）", isOn: $model.enableBridge)
                Text("需安装随附扩展及 Native Messaging 清单。全局快捷键 ⌃⌥Space 打开快速查找。桌面模拟输入需要辅助功能权限。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.cardBorder))

            VStack(alignment: .leading, spacing: 10) {
                Label("离线工具与迁移", systemImage: "wrench.and.screwdriver").font(.headline)
                HStack(spacing: 8) {
                    Button("离线检查密码") {
                        model.perform {
                            var counts: [String: Int] = [:]; var weak = 0
                            for e in model.entries where !e.deleted {
                                let p = try model.password(e); counts[p, default: 0] += 1; if p.count < 12 { weak += 1 }
                            }
                            health = "少于 12 字符：\(weak) 条；重复密码涉及：\(counts.values.filter { $0 > 1 }.reduce(0, +)) 条。未联网查询泄露库。"
                        }
                    }
                    Button("导出明文 CSV…") { model.exportCSV() }
                }
                if !health.isEmpty { Text(health).font(.caption).foregroundStyle(.secondary) }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.cardBorder))

            Text("网络仅由官网图标和手动 WebDAV 操作触发。配置不包含备份口令。Touch ID 的可用性取决于设备与应用签名。")
                .font(.caption).foregroundStyle(.secondary)
        }.onDisappear { model.savePreferences() }
    }
}
struct QuickView: View {
    @EnvironmentObject var model: AppModel
    @State var search = ""
    @FocusState private var focused: Bool
    private var results: [Entry] {
        model.entries.filter { e in
            !e.deleted && (search.isEmpty || [e.title, e.username, e.url, e.tags, e.note].contains { $0.localizedCaseInsensitiveContains(search) })
        }
    }
    var body: some View {
        SheetFrame(title: "快速查找") {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("输入网站、账号、网址或标签", text: $search)
                    .textFieldStyle(.plain)
                    .focused($focused)
                if !search.isEmpty {
                    Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.cardBorder))

            List(results) { entry in
                HStack(spacing: 10) {
                    SiteIcon(entry: entry, size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.title).font(.headline).lineLimit(1)
                        Text(entry.username.isEmpty ? (Site.url(entry.url)?.host ?? "未设置账号") : entry.username)
                            .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Button("复制密码") { model.perform { model.copy(try model.password(entry)); model.quick = false } }
                        .buttonStyle(.bordered).controlSize(.small)
                    Button("填充到原窗口") { model.perform { try Runtime.shared.autoType(entry: entry, model: model) } }
                        .buttonStyle(.borderedProminent).controlSize(.small)
                }.padding(.vertical, 3)
            }.frame(height: 300)
            Text("桌面填充默认不按回车提交。确认目标窗口，焦点变化时会中止。").font(.caption).foregroundStyle(.secondary)
        }
        .onAppear { focused = true }
    }
}
