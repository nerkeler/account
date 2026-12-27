import SwiftUI
import VaultCore

enum Theme {
    static let accent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.44, green: 0.82, blue: 0.66, alpha: 1)
            : NSColor(calibratedRed: 0.10, green: 0.46, blue: 0.36, alpha: 1)
    })
    static let cardBackground = Color(nsColor: .controlBackgroundColor)
    static let cardBorder = Color.primary.opacity(0.08)
    static let heroTop = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.09, green: 0.16, blue: 0.14, alpha: 1)
            : NSColor(calibratedRed: 0.93, green: 0.97, blue: 0.95, alpha: 1)
    })
    static let heroBottom = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.11, green: 0.12, blue: 0.13, alpha: 1)
            : NSColor(calibratedRed: 0.97, green: 0.98, blue: 0.98, alpha: 1)
    })
    static func strength(_ password: String) -> (label: String, color: Color) {
        let len = password.count
        let kinds = [
            password.contains(where: \.isUppercase),
            password.contains(where: \.isLowercase),
            password.contains(where: \.isNumber),
            password.contains(where: { !$0.isLetter && !$0.isNumber })
        ].filter { $0 }.count
        if len >= 16 && kinds >= 3 { return ("强 · \(len) 位", accent) }
        if len >= 12 && kinds >= 2 { return ("良 · \(len) 位", .orange) }
        return ("偏弱 · \(len) 位", .red)
    }
}

@main struct AccountNativeApp: App {
    @StateObject private var model = AppModel()
    var body: some Scene {
        WindowGroup("Account Native") {
            RootView().environmentObject(model).tint(Theme.accent)
                .frame(minWidth: 1040, minHeight: 680)
                .background(Color(nsColor: .windowBackgroundColor))
                .onAppear {
                    NSApplication.shared.setActivationPolicy(.regular)
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    Runtime.shared.start(model)
                }
        }
        .commands {
            CommandGroup(replacing: .newItem) { Button("新建账号") { model.edit() }.keyboardShortcut("n").disabled(!model.unlocked) }
            CommandMenu("密码库") {
                Button("立即锁定") { model.lock() }.keyboardShortcut("l", modifiers: [.command, .shift])
                Button("快速查找") { model.quick.toggle() }.keyboardShortcut("k")
                Divider()
                Button("导入 CSV…") { model.pickImport() }.disabled(!model.unlocked)
                Button("导出 CSV…") { model.exportCSV() }.disabled(!model.unlocked)
                Button("备份中心…") { model.sheet = .backup }.disabled(!model.unlocked)
            }
            CommandGroup(replacing: .appSettings) { Button("设置…") { model.sheet = .settings }.keyboardShortcut(",").disabled(!model.unlocked) }
        }
        MenuBarExtra("Account Native", systemImage: model.unlocked ? "lock.open" : "lock") {
            Button("打开密码库") {
                NSApp.activate(ignoringOtherApps: true)
                (NSApp.mainWindow ?? NSApp.windows.first { $0.canBecomeKey })?.makeKeyAndOrderFront(nil)
            }
            Button("快速查找") {
                NSApp.activate(ignoringOtherApps: true)
                (NSApp.mainWindow ?? NSApp.windows.first { $0.canBecomeKey })?.makeKeyAndOrderFront(nil)
                model.quick = true
            }.disabled(!model.unlocked)
            Button("锁定") { model.lock() }.disabled(!model.unlocked)
            Divider()
            Button("退出") { model.lock(); NSApp.terminate(nil) }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        Group { if model.unlocked { WorkspaceView() } else { UnlockView() } }
            .overlay {
                if model.busy {
                    ZStack {
                        Color.black.opacity(0.14)
                        ProgressView("正在安全处理…")
                            .padding(.horizontal, 32).padding(.vertical, 24)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.cardBorder))
                    }
                }
            }
            .alert("操作未完成", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
                Button("知道了") { model.error = nil }
            } message: { Text(model.error ?? "") }
            .sheet(item: $model.sheet, onDismiss: { model.editing = nil; if model.sheet == nil { model.imports = ImportResult() } }) { sheet in
                Group {
                    switch sheet {
                    case .integrations: IntegrationView()
                    case .create: CreateView()
                    case .edit: EditView(entry: model.editing)
                    case .generator: GeneratorView()
                    case .backup: BackupView()
                    case .settings: SettingsView()
                    case .importer: ImportView()
                    case .legacy: LegacyView()
                    case .changePassword: ChangePasswordView()
                    }
                }.environmentObject(model)
            }
            .sheet(isPresented: $model.quick) { QuickView().environmentObject(model) }
    }
}

struct UnlockView: View {
    @EnvironmentObject var model: AppModel
    @State private var password = ""
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 12) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(.tint)
                        .frame(width: 52, height: 52)
                        .background(Theme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Account Native").font(.title3.weight(.semibold))
                        Text("原生离线密码管理器").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text("账号井然有序。\n隐私留在本机。")
                    .font(.system(size: 36, weight: .bold))
                    .lineSpacing(8)
                    .padding(.top, 8)
                Text("把个人与工作账号放进独立加密密码库，按自己的顺序整理。只有在你主动获取图标或手动备份时才连接网络。")
                    .foregroundStyle(.secondary)
                    .lineSpacing(5)
                    .frame(maxWidth: 380, alignment: .leading)
                Spacer()
                VStack(alignment: .leading, spacing: 10) {
                    featureBadge("Argon2id + AES-256-GCM 整库加密", icon: "key.fill")
                    featureBadge("多身份独立文件与密钥隔离", icon: "person.2.fill")
                    featureBadge("无遥测 · 无后台同步 · 本地离线优先", icon: "internaldrive.fill")
                }
            }
            .padding(52)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(LinearGradient(colors: [Theme.heroTop, Theme.heroBottom], startPoint: .topLeading, endPoint: .bottomTrailing))

            Divider()

            VStack(alignment: .leading, spacing: 20) {
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.files.isEmpty ? "建立你的第一个密码库" : "欢迎回来").font(.title.bold())
                    Text("每个身份独立加密，主密码不会上传。").font(.callout).foregroundStyle(.secondary)
                }
                if !model.files.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("密码库").font(.caption).foregroundStyle(.secondary)
                            Picker("密码库", selection: Binding<String>(
                                get: { model.selectedFile?.lastPathComponent ?? "" },
                                set: { name in model.selectedFile = model.files.first { $0.lastPathComponent == name } }
                            )) {
                                ForEach(model.files, id: \.self) { file in
                                    Text(model.aliases[file.lastPathComponent] ?? String(file.deletingPathExtension().lastPathComponent.prefix(8)))
                                        .tag(file.lastPathComponent)
                                }
                            }
                            .labelsHidden()
                            .frame(maxWidth: .infinity)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("主密码").font(.caption).foregroundStyle(.secondary)
                            PeekFieldCore(placeholder: "输入主密码", text: $password)
                                .textFieldStyle(.roundedBorder)
                                .onSubmit {
                                    guard !password.isEmpty, !model.busy else { return }
                                    model.unlock(password: password)
                                    password = ""
                                }
                        }
                        Button {
                            model.unlock(password: password)
                            password = ""
                        } label: {
                            Text("解锁密码库").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(password.isEmpty || model.busy)

                        Button { model.unlockTouchID() } label: {
                            Label("使用 Touch ID 解锁", systemImage: "touchid").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.regular)
                        .disabled(model.busy)
                    }
                    .padding(20)
                    .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.cardBorder))
                }
                VStack(spacing: 10) {
                    Button { model.sheet = .create } label: {
                        Label("新建独立密码库…", systemImage: "plus.circle").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(model.busy)

                    Button { model.restore() } label: {
                        Label("从加密备份恢复…", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(model.busy)
                }
                Text("忘记主密码时，只能使用可解锁的设备或备份。\n没有默认密码，也没有服务器重置入口。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineSpacing(3)
                Spacer(minLength: 0)
            }
            .padding(44)
            .frame(width: 440)
            .background(Color(nsColor: .windowBackgroundColor))
        }
    }

    private func featureBadge(_ text: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tint)
                .frame(width: 24, height: 24)
                .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
            Text(text).font(.callout).foregroundStyle(.secondary)
        }
    }
}

struct WorkspaceView: View {
    @EnvironmentObject var model: AppModel
    var body: some View { if model.tableMode { FullTableView() } else { SplitWorkspaceView() } }
}

struct SplitWorkspaceView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "lock.shield.fill")
                        .font(.title3)
                        .foregroundStyle(.tint)
                        .frame(width: 34, height: 34)
                        .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.vault?.name ?? "密码库").font(.headline).lineLimit(1)
                        Text("独立身份 · 本机").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 10)

                List(selection: $model.collection) {
                    Section("账号整理") {
                        sidebarRow("全部账号", icon: "rectangle.stack", count: model.activeCount).tag("全部账号")
                        sidebarRow("收藏", icon: "star", count: model.favoriteCount).tag("收藏")
                        sidebarRow("回收站", icon: "trash", count: model.trashCount).tag("回收站")
                    }
                    Section("工具") {
                        Button { model.sheet = .integrations } label: { Label("连接与权限", systemImage: "puzzlepiece.extension") }.buttonStyle(.plain)
                        Button { model.sheet = .generator } label: { Label("密码生成器", systemImage: "wand.and.stars") }.buttonStyle(.plain)
                        Button { model.sheet = .backup } label: { Label("手动备份", systemImage: "externaldrive.badge.timemachine") }.buttonStyle(.plain)
                        Button { model.sheet = .settings } label: { Label("设置", systemImage: "slider.horizontal.3") }.buttonStyle(.plain)
                    }
                }.listStyle(.sidebar)

                Divider()
                VStack(alignment: .leading, spacing: 10) {
                    Label("离线优先", systemImage: "network.slash").font(.caption).foregroundStyle(.secondary)
                    Button { model.lock() } label: {
                        Label("锁定 / 切换身份", systemImage: "lock").frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(16)
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 260)
        } content: {
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(model.collection).font(.title2.bold())
                    Spacer()
                    Text("\(model.filtered.count)")
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                        .contentTransition(.numericText())
                        .animation(.default, value: model.filtered.count)
                }
                .padding([.horizontal, .top], 18).padding(.bottom, 10)

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary).font(.callout)
                    TextField("搜索网站、账号、标签或备注", text: $model.query).textFieldStyle(.plain)
                    if !model.query.isEmpty {
                        Button { model.query = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                        }.buttonStyle(.plain).help("清空搜索")
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.cardBorder))
                .padding(.horizontal, 16).padding(.bottom, 10)

                if model.filtered.isEmpty {
                    ContentUnavailableView {
                        Label(model.query.isEmpty ? "这里还没有账号" : "没有匹配的账号", systemImage: "rectangle.stack")
                    } description: {
                        Text(model.query.isEmpty ? "添加账号，或导入已有的浏览器密码。" : "试试其他名称、网址或标签。")
                    } actions: {
                        if model.query.isEmpty {
                            VStack(spacing: 10) {
                                Button("新建账号") { model.edit() }.buttonStyle(.borderedProminent)
                                HStack(spacing: 8) {
                                    Button("导入 CSV…") { model.pickImport() }
                                    Button("导入旧版数据库…") { model.sheet = .legacy }
                                }
                            }.padding(.top, 6)
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(model.filtered, selection: $model.selected) { entry in
                        HStack(spacing: 12) {
                            SiteIcon(entry: entry)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(entry.title).font(.headline).lineLimit(1)
                                    if entry.favorite {
                                        Image(systemName: "star.fill").font(.caption2).foregroundStyle(.orange)
                                    }
                                }
                                Text(entry.username.isEmpty ? "未设置账号" : entry.username)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            if let host = Site.url(entry.url)?.host {
                                Text(host)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                                    .frame(maxWidth: 96, alignment: .trailing)
                            }
                        }
                        .padding(.vertical, 6)
                        .tag(entry.id)
                        .onTapGesture(count: 2) { if !entry.deleted { model.edit(entry) } }
                        .contextMenu {
                            Button("复制账号") { model.copy(entry.username) }.disabled(entry.username.isEmpty)
                            Button("复制密码") { model.perform { model.copy(try model.password(entry)) } }
                            Divider()
                            Button("编辑") { model.edit(entry) }
                            Button(entry.favorite ? "取消收藏" : "收藏") { model.toggleFavorite(entry) }
                            Button("打开官网") { if let url = Site.url(entry.url) { NSWorkspace.shared.open(url) } }.disabled(Site.url(entry.url) == nil)
                            Divider()
                            Button("上移") { model.move(entry, by: -1) }
                            Button("下移") { model.move(entry, by: 1) }
                            Divider()
                            Button(entry.deleted ? "恢复" : "移入回收站") { model.trash(entry) }
                        }
                    }.listStyle(.inset)
                }

                Divider()
                HStack(spacing: 8) {
                    Menu {
                        Button("CSV 文件…") { model.pickImport() }
                        Button("旧版数据库…") { model.sheet = .legacy }
                    } label: {
                        Label("导入", systemImage: "square.and.arrow.down")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.cardBorder))

                    Spacer()

                    Button { model.tableMode.toggle() } label: {
                        Label(model.tableMode ? "三栏" : "表格视图", systemImage: model.tableMode ? "list.bullet" : "tablecells")
                            .font(.callout)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("切换列表 / 表格")
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
            }
            .navigationSplitViewColumnWidth(min: 300, ideal: 360, max: 540)
        } detail: {
            if let entry = model.current { DetailView(entry: entry).id(entry.id) }
            else {
                ContentUnavailableView("选择一个账号", systemImage: "key.horizontal", description: Text("密码只有在查看、复制或填充时才解密。"))
            }
        }
        .navigationTitle("Account Native")
        .toolbar {
            ToolbarItemGroup {
                Button { model.quick = true } label: { Label("快速查找", systemImage: "magnifyingglass") }
                Button { model.edit() } label: { Label("新建账号", systemImage: "plus") }
                Button { model.lock() } label: { Label("锁定", systemImage: "lock") }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Divider()
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.shield.fill").foregroundStyle(.tint)
                    Text(model.status).lineLimit(1)
                    Spacer()
                    Text("⌘N 新建 · ⌘K 快速查找 · ⇧⌘L 锁定").foregroundStyle(.secondary)
                }
                .font(.caption)
                .padding(.horizontal, 16).padding(.vertical, 7)
                .background(.bar)
            }
        }
    }

    private func sidebarRow(_ title: String, icon: String, count: Int) -> some View {
        HStack {
            Label(title, systemImage: icon)
            Spacer()
            if count > 0 {
                Text("\(count)").font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }
}

struct SiteIcon: View {
    let entry: Entry
    var size: CGFloat = 40
    var body: some View {
        Group {
            if let data = entry.icon, let image = NSImage(data: data) {
                Image(nsImage: image).resizable().scaledToFit().padding(size * 0.16)
            } else {
                Text(String(entry.title.prefix(1)).uppercased())
                    .font(.system(size: size * 0.44, weight: .semibold))
                    .foregroundStyle(.tint)
            }
        }
        .frame(width: size, height: size)
        .background(Theme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: size * 0.25))
        .overlay(RoundedRectangle(cornerRadius: size * 0.25).stroke(Theme.accent.opacity(0.15), lineWidth: 0.75))
    }
}

struct DetailView: View {
    @EnvironmentObject var model: AppModel
    let entry: Entry
    @State private var revealed: String?
    @State private var deleteConfirm = false
    @State private var history: [String] = []
    @State private var historyExpanded = false
    @State private var copied: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Header
                HStack(alignment: .center, spacing: 16) {
                    SiteIcon(entry: entry, size: 54)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(entry.title).font(.title.bold()).textSelection(.enabled)
                            if entry.deleted {
                                Text("回收站").font(.caption2.weight(.medium))
                                    .padding(.horizontal, 7).padding(.vertical, 2)
                                    .background(Color.red.opacity(0.14), in: Capsule())
                                    .foregroundStyle(.red)
                            }
                        }
                        Text(Site.url(entry.url)?.host ?? "未设置官网")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { model.toggleFavorite(entry) } label: {
                        Image(systemName: entry.favorite ? "star.fill" : "star")
                            .font(.title3)
                            .foregroundStyle(entry.favorite ? .orange : .secondary)
                    }
                    .buttonStyle(.plain)
                    .help(entry.favorite ? "取消收藏" : "收藏")
                }

                // Quick actions
                HStack(spacing: 10) {
                    Button { model.edit(entry) } label: {
                        Label("编辑账号", systemImage: "pencil")
                    }.buttonStyle(.borderedProminent)

                    Button {
                        model.perform { model.copy(try model.password(entry)) }
                        flashCopied("快速密码")
                    } label: {
                        Label(copied == "快速密码" ? "已复制密码" : "复制密码", systemImage: copied == "快速密码" ? "checkmark" : "key")
                    }.buttonStyle(.bordered)

                    if let url = Site.url(entry.url) {
                        Button { NSWorkspace.shared.open(url) } label: {
                            Label("打开官网", systemImage: "arrow.up.right.square")
                        }.buttonStyle(.bordered)
                    }
                }

                // Credentials Card
                VStack(alignment: .leading, spacing: 0) {
                    detailFieldRow("账号", value: entry.username) {
                        model.copy(entry.username)
                        flashCopied("账号")
                    }
                    Divider().padding(.leading, 16)

                    // Password row
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 8) {
                                Text("密码").font(.caption).foregroundStyle(.secondary)
                                if let pwd = revealed {
                                    let info = Theme.strength(pwd)
                                    Text(info.label)
                                        .font(.caption2.weight(.medium))
                                        .padding(.horizontal, 6).padding(.vertical, 1)
                                        .background(info.color.opacity(0.14), in: Capsule())
                                        .foregroundStyle(info.color)
                                }
                            }
                            Text(revealed ?? "••••••••••••••••")
                                .font(.system(.body, design: .monospaced))
                                .textSelection(.enabled)
                        }
                        Spacer()
                        Button {
                            model.perform { revealed = revealed == nil ? try model.password(entry) : nil }
                        } label: {
                            Image(systemName: revealed == nil ? "eye" : "eye.slash")
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.borderless)
                        .help("显示 / 隐藏密码")

                        Button {
                            model.perform { model.copy(try model.password(entry)) }
                            flashCopied("密码")
                        } label: {
                            Image(systemName: copied == "密码" ? "checkmark" : "doc.on.doc")
                                .foregroundStyle(copied == "密码" ? Theme.accent : Color.secondary)
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.borderless)
                        .help("复制密码")
                    }
                    .padding(16)

                    if !entry.url.isEmpty {
                        Divider().padding(.leading, 16)
                        detailFieldRow("官网", value: entry.url) {
                            model.copy(entry.url)
                            flashCopied("官网")
                        }
                    }
                }
                .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.cardBorder))

                // Tags & Notes Card
                if !entry.tags.isEmpty || !entry.note.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        if !entry.tags.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("标签").font(.caption).foregroundStyle(.secondary)
                                HStack(spacing: 6) {
                                    ForEach(entry.tags.split(separator: ","), id: \.self) { piece in
                                        let tag = piece.trimmingCharacters(in: .whitespaces)
                                        if !tag.isEmpty {
                                            Text(tag)
                                                .font(.caption.weight(.medium))
                                                .padding(.horizontal, 10).padding(.vertical, 4)
                                                .background(Theme.accent.opacity(0.12), in: Capsule())
                                                .foregroundStyle(.tint)
                                        }
                                    }
                                }
                            }
                        }
                        if !entry.tags.isEmpty && !entry.note.isEmpty { Divider() }
                        if !entry.note.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("备注").font(.caption).foregroundStyle(.secondary)
                                Text(entry.note).textSelection(.enabled).lineSpacing(5)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.cardBorder))
                }

                // Password History Card
                DisclosureGroup("密码历史（最多 5 次）", isExpanded: $historyExpanded) {
                    VStack(alignment: .leading, spacing: 10) {
                        if history.isEmpty {
                            Button("查看历史密码") {
                                model.perform {
                                    guard let v = model.vault else { throw VaultError.locked }
                                    history = try v.secret(for: entry).history
                                    if history.isEmpty { model.status = "该账号暂无历史密码记录" }
                                }
                            }.buttonStyle(.bordered).controlSize(.small)
                        } else {
                            ForEach(Array(history.enumerated()), id: \.offset) { idx, value in
                                HStack {
                                    Text(value).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                                    Spacer()
                                    Button {
                                        model.copy(value)
                                        flashCopied("history-\(idx)")
                                    } label: {
                                        Image(systemName: copied == "history-\(idx)" ? "checkmark" : "doc.on.doc")
                                            .foregroundStyle(copied == "history-\(idx)" ? Theme.accent : Color.secondary)
                                    }.buttonStyle(.borderless).help("复制历史密码")
                                }
                            }
                        }
                    }.padding(.top, 10)
                }
                .padding(16)
                .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.cardBorder))

                // Footer
                HStack {
                    Text("更新于 \(entry.modified.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    HStack(spacing: 8) {
                        Button { model.move(entry, by: -1) } label: { Image(systemName: "arrow.up") }.help("手动上移")
                        Button { model.move(entry, by: 1) } label: { Image(systemName: "arrow.down") }.help("手动下移")
                        Button(entry.deleted ? "恢复账号" : "移入回收站") { model.trash(entry) }
                        if entry.deleted { Button("永久删除", role: .destructive) { deleteConfirm = true } }
                    }
                }
                .padding(.top, 4)
            }
            .padding(28)
        }
        .onDisappear { revealed = nil; history = [] }
        .onChange(of: historyExpanded) { _, expanded in if !expanded { history = [] } }
        .task(id: revealed) {
            guard revealed != nil else { return }
            do { try await Task.sleep(nanoseconds: 20_000_000_000) } catch { return }
            revealed = nil
        }
        .confirmationDialog("永久删除这个账号？历史备份中可能仍存在该记录。", isPresented: $deleteConfirm) {
            Button("永久删除", role: .destructive) {
                model.perform { try model.vault?.remove(entry.id); model.refresh() }
            }
        }
    }

    private func flashCopied(_ key: String) {
        copied = key
        Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if copied == key { copied = nil }
        }
    }

    private func detailFieldRow(_ name: String, value: String, copy: @escaping () -> Void) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(name).font(.caption).foregroundStyle(.secondary)
                Text(value.isEmpty ? "—" : value).textSelection(.enabled)
            }
            Spacer()
            if !value.isEmpty {
                Button(action: copy) {
                    Image(systemName: copied == name ? "checkmark" : "doc.on.doc")
                        .foregroundStyle(copied == name ? Theme.accent : Color.secondary)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.borderless)
                .help("复制\(name)")
            }
        }
        .padding(16)
    }
}

struct FullTableView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("账号整理").font(.title.bold())
                    Text("\(model.vault?.name ?? "") · \(model.filtered.count) 条 · 按你的顺序排列").foregroundStyle(.secondary)
                }
                Spacer()
                Picker("分组", selection: $model.collection) {
                    Text("全部 (\(model.activeCount))").tag("全部账号")
                    Text("收藏 (\(model.favoriteCount))").tag("收藏")
                    Text("回收站 (\(model.trashCount))").tag("回收站")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 260)

                Button { model.tableMode = false } label: {
                    Label("返回三栏视图", systemImage: "sidebar.left")
                }
                Button { model.edit() } label: {
                    Label("新建账号", systemImage: "plus")
                }.buttonStyle(.borderedProminent)
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("搜索网站、账号、网址、标签或备注", text: $model.query).textFieldStyle(.plain)
                if !model.query.isEmpty {
                    Button { model.query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                    }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.cardBorder))

            Table(model.filtered, selection: $model.selected) {
                TableColumn("网站") { entry in
                    HStack(spacing: 8) {
                        SiteIcon(entry: entry, size: 22)
                        Text(entry.title).lineLimit(1)
                        if entry.favorite { Image(systemName: "star.fill").font(.caption2).foregroundStyle(.orange) }
                    }
                }.width(min: 150, ideal: 200)
                TableColumn("账号", value: \.username).width(min: 160, ideal: 220)
                TableColumn("官网", value: \.url).width(min: 180, ideal: 250)
                TableColumn("标签", value: \.tags).width(min: 80, ideal: 120)
                TableColumn("备注", value: \.note)
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.cardBorder))

            HStack(spacing: 8) {
                Button("导入 CSV…") { model.pickImport() }
                Divider().frame(height: 16)
                Button("编辑") { if let e = model.current { model.edit(e) } }.disabled(model.current == nil)
                Button("复制账号") { if let e = model.current { model.copy(e.username) } }.disabled(model.current == nil || model.current?.username.isEmpty == true)
                Button("复制密码") { if let e = model.current { model.perform { model.copy(try model.password(e)) } } }.disabled(model.current == nil)
                Divider().frame(height: 16)
                Button("上移") { if let e = model.current { model.move(e, by: -1) } }.disabled(model.current == nil)
                Button("下移") { if let e = model.current { model.move(e, by: 1) } }.disabled(model.current == nil)
                Button(model.current?.deleted == true ? "恢复" : "移入回收站") { if let e = model.current { model.trash(e) } }.disabled(model.current == nil)
                Spacer()
                Text(model.status).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(24)
        .navigationTitle("Account Native")
    }
}
