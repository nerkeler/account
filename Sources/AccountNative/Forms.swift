import SwiftUI
import VaultCore
import ImageIO

struct SheetFrame<Content: View>: View {
    let title: String
    var icon: String = "lock.shield.fill"
    var subtitle: String? = nil
    var width: CGFloat = 600
    var idealHeight: CGFloat = 560
    @ViewBuilder let content: Content
    @Environment(\.dismiss) var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.accent.opacity(0.14))
                        .frame(width: 36, height: 36)
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.title3.bold())
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(IconActionButtonStyle())
                .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .background(Theme.surfaceSubtle)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) { content }
                    .padding(24)
            }
            .scrollIndicators(.automatic)
            .background(Theme.canvas)
        }
        .frame(width: width, height: idealHeight)
    }
}

private struct StyledInput: View {
    var placeholder: String = ""
    @Binding var text: String
    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Theme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.border, lineWidth: 0.9))
    }
}

struct CreateView: View {
    @EnvironmentObject var model: AppModel
    @State var name = "个人"
    @State var password = ""
    @State var confirm = ""
    var nameTaken: Bool { model.aliases.values.contains { $0.caseInsensitiveCompare(name.trimmingCharacters(in: .whitespaces)) == .orderedSame } }

    var body: some View {
        SheetFrame(title: "新建独立密码库", icon: "plus.circle.fill", subtitle: "每个身份拥有独立加密文件与数据密钥", idealHeight: 460) {
            ElevatedCard(padding: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    LabeledField(title: "身份名称", hint: "例如：个人、工作") {
                        StyledInput(placeholder: "输入身份名称", text: $name)
                    }
                    PeekSecureField(title: "主密码", hint: "至少 8 位，包含字母和数字", placeholder: "输入主密码", text: $password)
                    PeekSecureField(title: "确认主密码", placeholder: "再次输入主密码", text: $confirm)

                    if !password.isEmpty {
                        StrengthMeterView(password: password)
                    }
                    if nameTaken {
                        Label("已存在同名密码库，请换一个名称。", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundStyle(.orange)
                    }
                    if !confirm.isEmpty && password != confirm {
                        Label("两次输入的主密码不一致。", systemImage: "xmark.circle.fill")
                            .font(.caption).foregroundStyle(.red)
                    }
                }
            }

            HStack {
                Label("Argon2id · AES-256-GCM · 本机保存", systemImage: "lock.shield")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button { model.create(name: name, password: password) } label: {
                    Label("创建密码库", systemImage: "checkmark")
                }
                .buttonStyle(PrimaryPillButtonStyle(compact: true))
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || nameTaken || Vault.passphraseIssue(password) != nil || password != confirm || model.busy)
            }
        }
    }
}

struct EditView: View {
    @EnvironmentObject var model: AppModel
    @State var item: Entry
    @State var password = ""
    @State var fetching = false
    @State var message = ""
    @State var iconTask: Task<Void, Never>?
    init(entry: Entry?) { _item = State(initialValue: entry ?? Entry(title: "", username: "")) }

    var body: some View {
        SheetFrame(title: model.editing == nil ? "新建账号" : "编辑账号", icon: model.editing == nil ? "plus.rectangle.fill" : "pencil.circle.fill", subtitle: "所有字段随密码库加密保存", idealHeight: 650) {
            ElevatedCard(padding: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        LabeledField(title: "网站名称") {
                            StyledInput(placeholder: "例如：GitHub", text: $item.title)
                        }
                        LabeledField(title: "账号") {
                            StyledInput(placeholder: "邮箱 / 用户名 / 手机号", text: $item.username)
                        }
                    }

                    LabeledField(title: "密码") {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                PeekFieldCore(placeholder: "输入或随机生成密码", text: $password)
                                Button("随机生成") {
                                    model.perform {
                                        let generated = try Crypto.password()
                                        withAnimation(Theme.springSnappy) { password = generated }
                                    }
                                }
                                .buttonStyle(SecondaryPillButtonStyle(compact: true))
                            }
                            if !password.isEmpty { StrengthMeterView(password: password) }
                        }
                    }

                    HStack(spacing: 12) {
                        LabeledField(title: "官网地址") {
                            StyledInput(placeholder: "https://example.com", text: $item.url)
                        }
                        LabeledField(title: "标签", hint: "逗号分隔") {
                            StyledInput(placeholder: "开发, 个人", text: $item.tags)
                        }
                    }
                }
            }

            ElevatedCard(padding: 16) {
                HStack(spacing: 14) {
                    SiteIcon(entry: item, size: 48)
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 8) {
                            Button(fetching ? "多路获取中…" : "获取官网图标") { fetchIcon() }
                                .buttonStyle(SecondaryPillButtonStyle(compact: true))
                                .disabled(fetching || Site.url(item.url) == nil)
                            Button("本地图片…") { chooseIcon() }
                                .buttonStyle(SecondaryPillButtonStyle(compact: true))
                            if item.icon != nil {
                                Button("移除") { withAnimation(Theme.springSnappy) { item.icon = nil } }
                                    .buttonStyle(SecondaryPillButtonStyle(compact: true, destructive: true))
                            }
                        }
                        Text(message.isEmpty ? "优先直连官网与 CDN 图标（支持重定向与根域名），受限时自动尝试公共图标回退。" : message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            ElevatedCard(padding: 16) {
                LabeledField(title: "备注") {
                    TextEditor(text: $item.note)
                        .font(.body)
                        .frame(height: 80)
                        .padding(6)
                        .background(Theme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.border, lineWidth: 0.8))
                }
            }

            HStack {
                Toggle("加入收藏", isOn: $item.favorite).toggleStyle(.switch)
                Spacer()
                Button {
                    model.perform {
                        model.save(item, password: password.isEmpty && model.editing != nil ? try model.password(item) : password)
                    }
                } label: {
                    Label("保存账号", systemImage: "checkmark")
                }
                .buttonStyle(PrimaryPillButtonStyle(compact: true))
                .keyboardShortcut(.defaultAction)
                .disabled(item.title.trimmingCharacters(in: .whitespaces).isEmpty || (model.editing == nil && password.isEmpty) || fetching)
            }
        }
        .onAppear { if model.editing != nil { model.perform { password = try model.password(item) } } }
        .onDisappear { password = ""; iconTask?.cancel() }
    }

    func chooseIcon() {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.png, .jpeg, .image]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        model.perform {
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size < 2 * 1024 * 1024 else { throw VaultError.invalid("图标不能超过 2 MB。") }
            item.icon = try normalize(Data(contentsOf: url))
        }
    }

    nonisolated func normalize(_ data: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = props[kCGImagePropertyPixelWidth] as? Int,
              let height = props[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= 4096, height <= 4096,
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 128] as CFDictionary),
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw VaultError.invalid("不是支持的安全图片格式。")
        }
        return png
    }

    func fetchIcon() {
        guard let site = Site.url(item.url), var components = URLComponents(url: site, resolvingAgainstBaseURL: false) else { return }
        components.scheme = "https"; components.path = "/"; components.query = nil; components.fragment = nil
        guard let origin = components.url, let host = origin.host else { return }
        fetching = true
        message = "正在尝试直连官网获取图标…"
        iconTask?.cancel()
        iconTask = Task {
            defer { fetching = false }
            do {
                try await Task.detached { try Site.publicHTTPS(origin) }.value

                func tryDownload(_ url: URL) async -> Data? {
                    guard !Task.isCancelled else { return nil }
                    do {
                        let (data, res, _) = try await Task.detached {
                            try await HTTP.getWithSafeRedirects(url, limit: 2 * 1024 * 1024, accept: "image/png,image/webp,image/x-icon,image/*;q=0.8,*/*;q=0.5")
                        }.value
                        guard res.statusCode == 200, !data.isEmpty else { return nil }
                        return try normalize(data)
                    } catch { return nil }
                }

                // 策略 1：跟随安全 HTTPS 重定向抓取首页 HTML 并提取高优先级图标（含 apple-touch-icon、CDN icon、og:image）
                var directCandidates: [URL] = []
                var resolvedOrigin = origin
                if let (htmlData, res, finalURL) = try? await Task.detached(operation: {
                    try await HTTP.getWithSafeRedirects(origin, limit: 768 * 1024, accept: "text/html,application/xhtml+xml,*/*;q=0.8")
                }).value, res.statusCode == 200 {
                    var finalComp = URLComponents(url: finalURL, resolvingAgainstBaseURL: false)
                    finalComp?.path = "/"; finalComp?.query = nil; finalComp?.fragment = nil
                    if let resolved = finalComp?.url { resolvedOrigin = resolved }
                    let html = String(data: htmlData, encoding: .utf8) ?? String(decoding: htmlData, as: UTF8.self)
                    directCandidates.append(contentsOf: IconDiscovery.extractHTMLCandidates(html: html, base: finalURL))
                }

                // 策略 2：常见标准图标路径（解析后域名 + 原域名）
                directCandidates.append(contentsOf: IconDiscovery.wellKnownCandidates(for: resolvedOrigin))
                if resolvedOrigin.host != origin.host {
                    directCandidates.append(contentsOf: IconDiscovery.wellKnownCandidates(for: origin))
                }

                // 策略 3：子域名回退至主域名（例如 login.example.com -> example.com）
                if let root = IconDiscovery.rootDomain(of: host), let rootOrigin = URL(string: "https://\(root)/") {
                    directCandidates.append(contentsOf: IconDiscovery.wellKnownCandidates(for: rootOrigin))
                }

                var seen = Set<String>()
                let uniqueDirect = directCandidates.filter { seen.insert($0.absoluteString).inserted }
                for candidate in uniqueDirect.prefix(10) {
                    try Task.checkCancellation()
                    if let png = await tryDownload(candidate) {
                        item.icon = png
                        message = "已从官网直连获取图标，保存账号后加密存储。"
                        return
                    }
                }

                // 策略 4：公共图标回退服务（当目标站点启用防爬虫或仅提供 SVG 时）
                message = "官网直连未命中，正在尝试公共图标回退…"
                var hostsToTry = [resolvedOrigin.host ?? host]
                if let root = IconDiscovery.rootDomain(of: host), !hostsToTry.contains(root) { hostsToTry.append(root) }
                for h in hostsToTry {
                    for fallbackURL in IconDiscovery.fallbackServiceCandidates(for: h) {
                        try Task.checkCancellation()
                        if let png = await tryDownload(fallbackURL) {
                            item.icon = png
                            message = "官网直连受限，已通过公共图标回退获取；保存后加密存储。"
                            return
                        }
                    }
                }

                message = "所有方式均未获取到可用图标，可点击「本地图片…」手动选择。"
            } catch {
                if Task.isCancelled { return }
                message = error.localizedDescription
            }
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
        SheetFrame(title: "密码生成器", icon: "wand.and.stars", subtitle: "系统安全随机源 · 排除易混淆字符", idealHeight: 430) {
            ElevatedCard(padding: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    Text(value)
                        .font(.system(size: 18, weight: .semibold, design: .monospaced))
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.center)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, minHeight: 64, alignment: .center)
                        .padding(14)
                        .background(Theme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.border, lineWidth: 0.9))

                    if !value.isEmpty { StrengthMeterView(password: value) }
                }
            }

            ElevatedCard(padding: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("密码长度").font(.callout.weight(.medium))
                        Spacer()
                        Text("\(Int(length)) 位")
                            .font(.callout.weight(.semibold).monospacedDigit())
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 10).padding(.vertical, 3)
                            .background(Theme.accent.opacity(0.12), in: Capsule())
                    }
                    Slider(value: $length, in: 8...128, step: 1) { _ in generate() }
                    Divider()
                    HStack(spacing: 16) {
                        Toggle("大写 A-Z", isOn: $upper)
                        Toggle("小写 a-z", isOn: $lower)
                        Toggle("数字 2-9", isOn: $digits)
                        Toggle("符号 !@#", isOn: $symbols)
                    }
                    .toggleStyle(.checkbox)
                    .onChange(of: upper) { _, _ in generate() }
                    .onChange(of: lower) { _, _ in generate() }
                    .onChange(of: digits) { _, _ in generate() }
                    .onChange(of: symbols) { _, _ in generate() }
                }
            }

            HStack {
                Button { generate() } label: { Label("重新生成", systemImage: "arrow.clockwise") }
                    .buttonStyle(SecondaryPillButtonStyle(compact: true))
                Spacer()
                Button { model.copy(value) } label: { Label("复制密码", systemImage: "doc.on.doc") }
                    .buttonStyle(PrimaryPillButtonStyle(compact: true))
                    .disabled(value.isEmpty)
            }
        }
        .onAppear(perform: generate)
        .onDisappear { value = "" }
    }

    func generate() {
        guard upper || lower || digits || symbols else { value = ""; return }
        model.perform { value = try Crypto.password(length: Int(length), upper: upper, lower: lower, digits: digits, symbols: symbols) }
    }
}

struct ImportView: View {
    @EnvironmentObject var model: AppModel
    @State var skip = true
    var body: some View {
        SheetFrame(title: "导入预览", icon: "square.and.arrow.down.fill", subtitle: "准备导入 \(model.imports.rows.count) 条账号到「\(model.vault?.name ?? "")」", idealHeight: 500) {
            Table(model.imports.rows) {
                TableColumn("网站") { Text($0.entry.title) }
                TableColumn("账号") { Text($0.entry.username) }
                TableColumn("网址") { Text($0.entry.url) }
            }
            .frame(height: 250)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.border, lineWidth: 0.9))

            Toggle("跳过网址和账号完全相同的已有记录", isOn: $skip)
            if !model.imports.warnings.isEmpty {
                ElevatedCard(padding: 12) {
                    ScrollView {
                        Text(model.imports.warnings.joined(separator: "\n"))
                            .font(.caption).foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }.frame(maxHeight: 70)
                }
            }
            HStack {
                Text("确认后一次性原子保存；失败不会部分导入。").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button { model.finishImport(skipDuplicates: skip) } label: { Label("确认导入", systemImage: "checkmark") }
                    .buttonStyle(PrimaryPillButtonStyle(compact: true))
                    .disabled(model.imports.rows.isEmpty)
            }
        }
    }
}

struct LegacyView: View {
    @EnvironmentObject var model: AppModel
    @State var database: URL?
    @State var key = ""
    @State var format = Legacy.Format.python

    var body: some View {
        SheetFrame(title: "迁移旧版数据库", icon: "tray.and.arrow.down.fill", subtitle: "只读打开旧文件，不会修改原数据库", idealHeight: 385) {
            ElevatedCard(padding: 18) {
                VStack(alignment: .leading, spacing: 16) {
                    LabeledField(title: "旧版格式") {
                        Picker("旧版格式", selection: $format) {
                            ForEach(Legacy.Format.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented).labelsHidden()
                    }

                    LabeledField(title: "旧版数据库文件", hint: "account.db") {
                        HStack(spacing: 10) {
                            Button("选择数据库…") {
                                let p = NSOpenPanel(); if p.runModal() == .OK { database = p.url }
                            }.buttonStyle(SecondaryPillButtonStyle(compact: true))
                            Text(database?.lastPathComponent ?? "尚未选择")
                                .font(.callout)
                                .foregroundStyle(database == nil ? .secondary : .primary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }

                    LabeledField(title: "旧版密钥", hint: "aesKey") {
                        HStack(spacing: 8) {
                            PeekFieldCore(placeholder: "粘贴或从文件读取旧版密钥", text: $key)
                            Button("从文件读取…") {
                                let p = NSOpenPanel()
                                if p.runModal() == .OK, let url = p.url {
                                    model.perform {
                                        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                                        guard size < 4096 else { throw VaultError.invalid("密钥文件过大。") }
                                        key = try String(contentsOf: url, encoding: .utf8)
                                    }
                                }
                            }.buttonStyle(SecondaryPillButtonStyle(compact: true))
                        }
                    }
                }
            }

            HStack {
                Spacer()
                Button {
                    guard let database else { return }
                    let keyText = key, legacyFormat = format
                    model.run({ try Legacy.load(database: database, key: keyText, format: legacyFormat) }, done: { result in
                        model.imports = result; key = ""; model.sheet = .importer
                    })
                } label: {
                    Label("读取并预览", systemImage: "arrow.right.circle.fill")
                }
                .buttonStyle(PrimaryPillButtonStyle(compact: true))
                .disabled(database == nil || key.isEmpty || model.busy)
            }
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
        SheetFrame(title: "修改主密码", icon: "key.viewfinder", subtitle: "重新封装数据密钥，历史备份不受影响", idealHeight: 490) {
            ElevatedCard(padding: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    PeekSecureField(title: "当前主密码", placeholder: "输入当前主密码", text: $old)
                    PeekSecureField(title: "新主密码", hint: "至少 8 位，包含字母和数字", placeholder: "输入新主密码", text: $new)
                    PeekSecureField(title: "确认新主密码", placeholder: "再次输入新主密码", text: $confirm)
                    if !new.isEmpty { StrengthMeterView(password: new) }
                    Toggle("同时轮换底层数据密钥（更彻底，轮换后需重新启用 Touch ID）", isOn: $rotate)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack {
                Text("更改主密码不会撤销已导出的历史备份。").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button {
                    guard let v = model.vault else { return }; let location = v.location
                    let oldPass = old, newPass = new, shouldRotate = rotate
                    model.run({
                        let check = try Vault.read(location); try check.unlock(oldPass); check.lock()
                        if shouldRotate { try v.rotateDataKey(newPassword: newPass); DeviceKey.remove(id: v.envelope.id.uuidString) }
                        else { try v.changePassword(newPass) }
                    }, done: { _ in
                        model.sheet = nil; old = ""; new = ""; confirm = ""
                        model.notify(shouldRotate ? "主密码与数据密钥已轮换" : "主密码已更新")
                    })
                } label: { Label("保存新密码", systemImage: "checkmark") }
                .buttonStyle(PrimaryPillButtonStyle(compact: true))
                .disabled(old.isEmpty || Vault.passphraseIssue(new) != nil || new != confirm || model.busy)
            }
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @State var health = ""

    var body: some View {
        SheetFrame(title: "设置", icon: "slider.horizontal.3", subtitle: "自动锁定、剪贴板保护与离线工具", idealHeight: 575) {
            ElevatedCard(padding: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    Label("安全与自动锁定", systemImage: "lock.shield.fill").font(.headline)
                    HStack(spacing: 16) {
                        LabeledField(title: "闲置自动锁定") {
                            Picker("闲置自动锁定", selection: $model.lockMinutes) {
                                Text("1 分钟").tag(1); Text("5 分钟").tag(5); Text("15 分钟").tag(15)
                            }.labelsHidden().frame(maxWidth: .infinity, alignment: .leading)
                        }
                        LabeledField(title: "剪贴板自动清理") {
                            Picker("剪贴板自动清理", selection: $model.clipboardSeconds) {
                                Text("15 秒").tag(15); Text("30 秒").tag(30); Text("60 秒").tag(60)
                            }.labelsHidden().frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    HStack(spacing: 8) {
                        Button("修改主密码…") { model.sheet = .changePassword }.buttonStyle(SecondaryPillButtonStyle(compact: true))
                        Button("启用 Touch ID") { model.enableTouchID() }.buttonStyle(SecondaryPillButtonStyle(compact: true))
                        Button("关闭 Touch ID") {
                            if let v = model.vault { DeviceKey.remove(id: v.envelope.id.uuidString); model.notify("已移除设备快捷解锁密钥") }
                        }.buttonStyle(SecondaryPillButtonStyle(compact: true))
                    }
                }
            }

            ElevatedCard(padding: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    Label("浏览器与系统集成", systemImage: "puzzlepiece.extension.fill").font(.headline)
                    Button("连接与权限向导（Touch ID、辅助功能、扩展）…") { model.sheet = .integrations }
                        .buttonStyle(SecondaryPillButtonStyle(compact: true))
                    Toggle("允许 Chrome / Edge 请求填充（每次需在本机确认）", isOn: $model.enableBridge)
                        .toggleStyle(.switch)
                    Text("全局快捷键 ⌃⌥Space 唤起快速查找，桌面模拟输入需授权系统辅助功能。")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            ElevatedCard(padding: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    Label("离线工具与迁移", systemImage: "wrench.and.screwdriver.fill").font(.headline)
                    HStack(spacing: 8) {
                        Button("离线检查密码强度") {
                            model.perform {
                                var counts: [String: Int] = [:]; var weak = 0
                                for e in model.entries where !e.deleted {
                                    let p = try model.password(e); counts[p, default: 0] += 1; if p.count < 12 { weak += 1 }
                                }
                                health = "少于 12 字符：\(weak) 条；重复密码涉及：\(counts.values.filter { $0 > 1 }.reduce(0, +)) 条（纯本地检测，未联网）。"
                            }
                        }.buttonStyle(SecondaryPillButtonStyle(compact: true))
                        Button("导出明文 CSV…") { model.exportCSV() }.buttonStyle(SecondaryPillButtonStyle(compact: true))
                    }
                    if !health.isEmpty {
                        Text(health).font(.caption).foregroundStyle(Theme.accent)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }.onDisappear { model.savePreferences() }
    }
}

struct QuickView: View {
    @EnvironmentObject var model: AppModel
    @State var search = ""
    @FocusState private var focused: Bool
    @Environment(\.dismiss) var dismiss

    private var results: [Entry] {
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return model.entries.filter { e in
            !e.deleted && (q.isEmpty ||
                e.title.localizedCaseInsensitiveContains(q) ||
                e.username.localizedCaseInsensitiveContains(q) ||
                e.url.localizedCaseInsensitiveContains(q) ||
                e.tags.localizedCaseInsensitiveContains(q) ||
                e.note.localizedCaseInsensitiveContains(q))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                TextField("快速查找网站、账号、网址或标签…", text: $search)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($focused)
                if !search.isEmpty {
                    Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }.buttonStyle(.plain)
                }
                Button { dismiss() } label: {
                    Text("ESC").font(.caption2.weight(.semibold).monospaced())
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 5))
                }.buttonStyle(.plain).keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(Theme.surface)

            Divider()

            ScrollView {
                LazyVStack(spacing: 4) {
                    if results.isEmpty {
                        Text("没有找到匹配的账号")
                            .font(.callout).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity).padding(.vertical, 48)
                    } else {
                        ForEach(results) { entry in
                            HStack(spacing: 12) {
                                SiteIcon(entry: entry, size: 36)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.title).font(.callout.weight(.semibold)).lineLimit(1)
                                    Text(entry.username.isEmpty ? (Site.url(entry.url)?.host ?? "未设置账号") : entry.username)
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Button("复制密码") {
                                    model.perform { model.copy(try model.password(entry)); model.quick = false }
                                }.buttonStyle(SecondaryPillButtonStyle(compact: true))
                                Button("填充到原窗口") {
                                    model.perform { try Runtime.shared.autoType(entry: entry, model: model) }
                                }.buttonStyle(PrimaryPillButtonStyle(compact: true))
                            }
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(Theme.surface.opacity(0.7), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }
                .padding(12)
            }
            .frame(height: 320)
            .background(Theme.canvas)

            Divider()
            HStack {
                Image(systemName: "keyboard").foregroundStyle(.secondary)
                Text("桌面填充默认不按回车提交，焦点变化时自动中止。").font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 18).padding(.vertical, 10)
            .background(Theme.surfaceSubtle)
        }
        .frame(width: 580)
        .onAppear { focused = true }
    }
}

struct VaultAvatarView: View {
    let profile: VaultProfile
    var size: CGFloat = 36

    var body: some View {
        let pair = Theme.iconPalettes[abs(profile.colorIndex) % Theme.iconPalettes.count]
        Group {
            if let data = profile.avatar, let img = NSImage(data: data) {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).strokeBorder(Theme.border, lineWidth: 0.8))
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                        .fill(LinearGradient(colors: [pair.0, pair.1], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: profile.symbol.isEmpty ? "lock.shield.fill" : profile.symbol)
                        .font(.system(size: size * 0.44, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: size, height: size)
                .overlay(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8))
            }
        }
    }
}

struct VaultProfileCard: View {
    let name: String
    let profile: VaultProfile
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                VaultAvatarView(profile: profile, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.callout.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                    Text(profile.subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "pencil")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(hovered ? Theme.accent : Color.secondary)
                    .opacity(hovered ? 1.0 : 0.65)
            }
            .padding(10)
            .background(Theme.surface.opacity(hovered ? 0.96 : 0.72), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(hovered ? Theme.accent.opacity(0.45) : Theme.border, lineWidth: hovered ? 1.0 : 0.8))
        }
        .buttonStyle(.plain)
        .help("点击自定义身份资料与头像")
        .animation(.easeOut(duration: 0.14), value: hovered)
        .onHover { hovered = $0 }
    }
}

struct ProfileView: View {
    @EnvironmentObject var model: AppModel
    @State private var name = ""
    @State private var profile = VaultProfile()

    private let symbols = [
        "lock.shield.fill", "person.fill", "briefcase.fill", "star.fill",
        "laptopcomputer", "sparkles", "globe.asia.australia.fill", "key.fill",
        "house.fill", "heart.fill", "bolt.fill", "crown.fill"
    ]

    var body: some View {
        SheetFrame(title: "自定义身份资料", icon: "person.crop.circle.badge.checkmark", subtitle: "修改身份名称、简介与个性化图标，全部加密保存在本机密码库中", idealHeight: 590) {
            ElevatedCard(padding: 18) {
                HStack(spacing: 16) {
                    VaultAvatarView(profile: profile, size: 64)
                        .shadow(color: Color.black.opacity(0.12), radius: 8, x: 0, y: 4)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(name.trimmingCharacters(in: .whitespaces).isEmpty ? "未命名身份" : name)
                            .font(.title3.bold())
                            .lineLimit(1)
                        Text(profile.subtitle.trimmingCharacters(in: .whitespaces).isEmpty ? "独立身份 · 离线本机" : profile.subtitle)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        HStack(spacing: 8) {
                            Button("上传头像图片…") { chooseAvatar() }
                                .buttonStyle(SecondaryPillButtonStyle(compact: true))
                            if profile.avatar != nil {
                                Button("恢复图标模式") { withAnimation(Theme.springSnappy) { profile.avatar = nil } }
                                    .buttonStyle(SecondaryPillButtonStyle(compact: true, destructive: true))
                            }
                        }
                        .padding(.top, 2)
                    }
                    Spacer()
                }
            }

            ElevatedCard(padding: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    LabeledField(title: "身份名称", hint: "例如：个人空间、工作账号") {
                        StyledInput(placeholder: "输入身份名称", text: $name)
                    }
                    LabeledField(title: "个人简介 / 标签", hint: "显示在侧边栏身份名称下方") {
                        StyledInput(placeholder: "独立身份 · 离线本机", text: $profile.subtitle)
                    }
                }
            }

            ElevatedCard(padding: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    LabeledField(title: "主题配色") {
                        HStack(spacing: 10) {
                            ForEach(0..<Theme.iconPalettes.count, id: \.self) { idx in
                                let pair = Theme.iconPalettes[idx]
                                Button {
                                    withAnimation(Theme.springSnappy) {
                                        profile.avatar = nil
                                        profile.colorIndex = idx
                                    }
                                } label: {
                                    Circle()
                                        .fill(LinearGradient(colors: [pair.0, pair.1], startPoint: .topLeading, endPoint: .bottomTrailing))
                                        .frame(width: 28, height: 28)
                                        .overlay(
                                            Circle().strokeBorder(Color.white, lineWidth: profile.avatar == nil && profile.colorIndex == idx ? 2.5 : 0)
                                        )
                                        .overlay(
                                            Circle().strokeBorder(Theme.accent, lineWidth: profile.avatar == nil && profile.colorIndex == idx ? 1.5 : 0).padding(-3)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    LabeledField(title: "精选图标") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                            ForEach(symbols, id: \.self) { sym in
                                let active = profile.avatar == nil && profile.symbol == sym
                                Button {
                                    withAnimation(Theme.springSnappy) {
                                        profile.avatar = nil
                                        profile.symbol = sym
                                    }
                                } label: {
                                    Image(systemName: sym)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(active ? Theme.accent : .secondary)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 36)
                                        .background(active ? Theme.accent.opacity(0.14) : Theme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(active ? Theme.accent.opacity(0.55) : Theme.border, lineWidth: active ? 1.2 : 0.8))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }

            HStack {
                Spacer()
                Button { model.saveProfile(name: name, profile: profile) } label: {
                    Label("保存身份资料", systemImage: "checkmark")
                }
                .buttonStyle(PrimaryPillButtonStyle(compact: true))
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .onAppear {
            name = model.vault?.name ?? ""
            profile = model.profile
        }
    }

    private func chooseAvatar() {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.png, .jpeg, .image]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        model.perform {
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size < 2 * 1024 * 1024 else { throw VaultError.invalid("头像不能超过 2 MB。") }
            let raw = try Data(contentsOf: url)
            guard let source = CGImageSourceCreateWithData(raw as CFData, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 256] as CFDictionary),
                  let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
                throw VaultError.invalid("不是支持的图片格式。")
            }
            profile.avatar = png
        }
    }
}

