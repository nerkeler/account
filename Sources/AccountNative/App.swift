import SwiftUI
import VaultCore

@main struct AccountNativeApp: App {
    @StateObject private var model = AppModel()
    var body: some Scene {
        WindowGroup("Account Native") {
            RootView().environmentObject(model).tint(Theme.accent)
                .frame(minWidth: 1060, minHeight: 700)
                .background(Theme.canvas)
                .onAppear {
                    NSApplication.shared.setActivationPolicy(.regular)
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    Runtime.shared.start(model)
                }
        }
        .windowStyle(.hiddenTitleBar)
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
        ZStack {
            if model.unlocked {
                WorkspaceView()
                    .transition(.opacity.combined(with: .scale(scale: 0.985)))
            } else {
                UnlockView()
                    .transition(.opacity.combined(with: .scale(scale: 1.015)))
            }
        }
        .animation(Theme.springSmooth, value: model.unlocked)
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                FloatingToast(message: toast)
                    .padding(.bottom, 42)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(20)
            }
        }
        .overlay {
            if model.busy {
                ZStack {
                    Color.black.opacity(0.18).ignoresSafeArea()
                    HStack(spacing: 12) {
                        ProgressView().controlSize(.small)
                        Text("正在安全处理…").font(.callout.weight(.medium))
                    }
                    .padding(.horizontal, 24).padding(.vertical, 16)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.borderStrong, lineWidth: 0.9))
                    .shadow(color: Color.black.opacity(0.22), radius: 20, x: 0, y: 8)
                }
                .transition(.opacity)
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
    @State private var pulse = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 0) {
            // Left atmospheric hero panel
            ZStack {
                LinearGradient(colors: [Theme.heroTop, Theme.heroBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle()
                    .fill(Theme.accent.opacity(scheme == .dark ? 0.16 : 0.12))
                    .frame(width: 420, height: 420)
                    .blur(radius: 90)
                    .offset(x: pulse ? -50 : -110, y: pulse ? -120 : -80)
                    .animation(.easeInOut(duration: 7).repeatForever(autoreverses: true), value: pulse)
                Circle()
                    .fill(Color.cyan.opacity(scheme == .dark ? 0.10 : 0.08))
                    .frame(width: 340, height: 340)
                    .blur(radius: 85)
                    .offset(x: pulse ? 120 : 70, y: pulse ? 140 : 190)
                    .animation(.easeInOut(duration: 8.5).repeatForever(autoreverses: true), value: pulse)

                VStack(alignment: .leading, spacing: 26) {
                    Spacer().frame(height: 12)
                    HStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .fill(LinearGradient(colors: [Theme.accent, Theme.accentDeep], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 52, height: 52)
                                .shadow(color: Theme.accent.opacity(0.32), radius: 12, x: 0, y: 6)
                            Image(systemName: "lock.shield.fill")
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Account Native").font(.title3.bold())
                            Text("Apple Silicon · 原生离线密码库").font(.caption).foregroundStyle(.secondary)
                        }
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        Text("账号井然有序，\n隐私留在本机。")
                            .font(.system(size: 38, weight: .bold, design: .rounded))
                            .lineSpacing(8)
                        Text("把个人与工作身份放进独立加密密码库，按自己的顺序整理。只有在你主动获取图标或手动备份时才连接网络。")
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .lineSpacing(5)
                            .frame(maxWidth: 400, alignment: .leading)
                    }

                    Spacer()

                    VStack(alignment: .leading, spacing: 12) {
                        heroFeature("Argon2id + AES-256-GCM 整库加密", subtitle: "每次写入独立随机 nonce，杜绝明文索引", icon: "key.fill")
                        heroFeature("多身份独立文件隔离", subtitle: "个人与工作各自独立主密码与数据密钥", icon: "person.2.fill")
                        heroFeature("零遥测 · 纯离线优先", subtitle: "不上传主密码，支持本地与坚果云加密备份", icon: "internaldrive.fill")
                    }
                }
                .padding(52)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            Divider()

            // Right unlock panel
            VStack(alignment: .leading, spacing: 22) {
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.files.isEmpty ? "建立你的第一个密码库" : "欢迎回来")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                    Text("每个身份独立加密，主密码仅在本地验证。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                if !model.files.isEmpty {
                    ElevatedCard(padding: 22, cornerRadius: 16) {
                        VStack(alignment: .leading, spacing: 16) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("选择身份密码库").font(.caption.weight(.medium)).foregroundStyle(.secondary)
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
                                Text("主密码").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                PeekFieldCore(placeholder: "输入主密码", text: $password)
                                    .padding(.horizontal, 10).padding(.vertical, 8)
                                    .background(Theme.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.border, lineWidth: 0.9))
                                    .textFieldStyle(.plain)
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
                                Label("解锁密码库", systemImage: "lock.open.fill")
                            }
                            .buttonStyle(PrimaryPillButtonStyle(fullWidth: true))
                            .disabled(password.isEmpty || model.busy)

                            Button { model.unlockTouchID() } label: {
                                Label("使用 Touch ID 解锁", systemImage: "touchid")
                            }
                            .buttonStyle(SecondaryPillButtonStyle(fullWidth: true))
                            .disabled(model.busy)
                        }
                    }
                }

                VStack(spacing: 10) {
                    if model.files.isEmpty {
                        Button { model.sheet = .create } label: {
                            Label("新建独立密码库…", systemImage: "plus.circle.fill")
                        }
                        .buttonStyle(PrimaryPillButtonStyle(fullWidth: true))
                        .disabled(model.busy)
                    } else {
                        Button { model.sheet = .create } label: {
                            Label("新建独立密码库…", systemImage: "plus.circle")
                        }
                        .buttonStyle(SecondaryPillButtonStyle(fullWidth: true))
                        .disabled(model.busy)
                    }

                    Button { model.restore() } label: {
                        Label("从加密备份恢复…", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(SecondaryPillButtonStyle(fullWidth: true))
                    .disabled(model.busy)
                }

                Text("忘记主密码时，只能使用可解锁的设备或加密备份恢复。没有默认密码，也没有云端重置入口。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineSpacing(4)
                Spacer(minLength: 0)
            }
            .padding(44)
            .frame(width: 450)
            .background(Theme.canvas)
        }
        .onAppear { pulse = true }
    }

    private func heroFeature(_ title: String, subtitle: String, icon: String) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 30, height: 30)
                .background(Theme.accent.opacity(0.13), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.semibold))
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct WorkspaceView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        ZStack {
            if model.tableMode {
                FullTableView()
                    .transition(.opacity.combined(with: .scale(scale: 0.99)))
            } else {
                SplitWorkspaceView()
                    .transition(.opacity.combined(with: .scale(scale: 0.99)))
            }
        }
        .animation(Theme.springSmooth, value: model.tableMode)
    }
}

struct SplitWorkspaceView: View {
    @EnvironmentObject var model: AppModel
    @Namespace private var navSpace

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                // Column 1: Sleek Custom Sidebar
                sidebarColumn
                    .frame(width: 224)
                    .background(Theme.surfaceSubtle)

                Divider()

                // Column 2: Account List Column
                listColumn
                    .frame(minWidth: 310, idealWidth: 340, maxWidth: 400)
                    .background(Theme.canvas)

                Divider()

                // Column 3: Detail Canvas
                detailColumn
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.canvas)
            }

            // Minimal refined bottom bar
            Divider()
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Circle().fill(Theme.accent).frame(width: 6, height: 6)
                    Text(model.status).lineLimit(1)
                }
                Spacer()
                HStack(spacing: 14) {
                    shortcutHint("⌘N", "新建")
                    shortcutHint("⌘K", "快速查找")
                    shortcutHint("⇧⌘L", "锁定")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 18)
            .padding(.vertical, 7)
            .background(Theme.surfaceSubtle)
        }
    }

    private var sidebarColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Top traffic-light breathing space
            Spacer().frame(height: 36)

            // Vault Identity Badge
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(LinearGradient(colors: [Theme.accent, Theme.accentDeep], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 34, height: 34)
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.vault?.name ?? "密码库").font(.callout.weight(.semibold)).lineLimit(1)
                    Text("独立身份 · 离线本机").font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(10)
            .background(Theme.surface.opacity(0.72), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.border, lineWidth: 0.8))
            .padding(.horizontal, 12)
            .padding(.bottom, 18)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("账号整理")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 10)
                            .padding(.bottom, 2)
                        SidebarNavItem(title: "全部账号", icon: "rectangle.stack.fill", count: model.activeCount, active: model.collection == "全部账号", namespace: navSpace) {
                            withAnimation(Theme.springSnappy) { model.collection = "全部账号"; model.refresh() }
                        }
                        SidebarNavItem(title: "收藏", icon: "star.fill", iconColor: .orange, count: model.favoriteCount, active: model.collection == "收藏", namespace: navSpace) {
                            withAnimation(Theme.springSnappy) { model.collection = "收藏"; model.refresh() }
                        }
                        SidebarNavItem(title: "回收站", icon: "trash.fill", count: model.trashCount, active: model.collection == "回收站", namespace: navSpace) {
                            withAnimation(Theme.springSnappy) { model.collection = "回收站"; model.refresh() }
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("工具与集成")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 10)
                            .padding(.bottom, 2)
                        SidebarToolItem(title: "连接与权限", icon: "puzzlepiece.extension") { model.sheet = .integrations }
                        SidebarToolItem(title: "密码生成器", icon: "wand.and.stars") { model.sheet = .generator }
                        SidebarToolItem(title: "手动备份", icon: "externaldrive.badge.timemachine") { model.sheet = .backup }
                        SidebarToolItem(title: "设置", icon: "slider.horizontal.3") { model.sheet = .settings }
                    }
                }
                .padding(.horizontal, 12)
            }
            .scrollIndicators(.hidden)

            Spacer(minLength: 8)

            VStack(spacing: 8) {
                Button { model.lock() } label: {
                    Label("锁定 / 切换身份", systemImage: "lock.fill")
                }
                .buttonStyle(SecondaryPillButtonStyle(fullWidth: true, compact: true))
            }
            .padding(14)
        }
    }

    private var listColumn: some View {
        VStack(spacing: 0) {
            // Header
            HStack(alignment: .center, spacing: 8) {
                Text(model.collection)
                    .font(.title3.bold())
                Text("\(model.filtered.count)")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(Theme.accent.opacity(0.12), in: Capsule())
                    .contentTransition(.numericText())
                    .animation(Theme.springSnappy, value: model.filtered.count)
                Spacer()
                Button { model.quick = true } label: {
                    Image(systemName: "magnifyingglass")
                }
                .buttonStyle(IconActionButtonStyle())
                .help("快速查找 (⌘K)")

                Button { model.edit() } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(LinearGradient(colors: [Theme.accent, Theme.accentDeep], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .shadow(color: Theme.accent.opacity(0.28), radius: 5, x: 0, y: 2)
                }
                .buttonStyle(.plain)
                .help("新建账号 (⌘N)")
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 10)

            ModernSearchField(placeholder: "搜索网站、账号、标签或备注", text: $model.query)
                .padding(.horizontal, 14)
                .padding(.bottom, 10)

            if model.filtered.isEmpty {
                VStack(spacing: 14) {
                    Spacer()
                    ZStack {
                        Circle()
                            .fill(Theme.accent.opacity(0.10))
                            .frame(width: 64, height: 64)
                        Image(systemName: model.query.isEmpty ? "rectangle.stack.badge.plus" : "magnifyingglass")
                            .font(.system(size: 26, weight: .medium))
                            .foregroundStyle(Theme.accent)
                    }
                    VStack(spacing: 5) {
                        Text(model.query.isEmpty ? "这里还没有账号" : "没有匹配的账号").font(.headline)
                        Text(model.query.isEmpty ? "添加你的第一个账号，或导入已有数据。" : "试试其他关键词、域名或标签。")
                            .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    if model.query.isEmpty {
                        VStack(spacing: 8) {
                            Button { model.edit() } label: { Label("新建账号", systemImage: "plus") }
                                .buttonStyle(PrimaryPillButtonStyle(compact: true))
                            HStack(spacing: 8) {
                                Button("导入 CSV…") { model.pickImport() }.buttonStyle(SecondaryPillButtonStyle(compact: true))
                                Button("旧版数据库…") { model.sheet = .legacy }.buttonStyle(SecondaryPillButtonStyle(compact: true))
                            }
                        }.padding(.top, 4)
                    }
                    Spacer()
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(model.filtered) { entry in
                            AccountRowView(
                                entry: entry,
                                isSelected: model.selected == entry.id,
                                onSelect: { withAnimation(Theme.springSnappy) { model.selected = entry.id } },
                                onDoubleClick: { if !entry.deleted { model.edit(entry) } },
                                onCopyUser: { model.copy(entry.username) },
                                onCopyPass: { model.perform { model.copy(try model.password(entry)) } }
                            )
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
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                }
                .scrollIndicators(.automatic)
            }

            Divider()
            HStack(spacing: 8) {
                Menu {
                    Button("导入 CSV 文件…") { model.pickImport() }
                    Button("迁移旧版数据库…") { model.sheet = .legacy }
                } label: {
                    Label("导入", systemImage: "square.and.arrow.down")
                        .font(.callout.weight(.medium))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.border, lineWidth: 0.9))

                Spacer()

                Button { withAnimation(Theme.springSmooth) { model.tableMode = true } } label: {
                    Label("表格视图", systemImage: "tablecells")
                }
                .buttonStyle(SecondaryPillButtonStyle(compact: true))
                .help("切换到全宽表格整理模式")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Theme.surfaceSubtle.opacity(0.6))
        }
    }

    private var detailColumn: some View {
        Group {
            if let entry = model.current {
                DetailView(entry: entry)
                    .id(entry.id)
                    .transition(.opacity.combined(with: .offset(y: 4)))
            } else {
                VStack(spacing: 14) {
                    ZStack {
                        Circle().fill(Theme.accent.opacity(0.08)).frame(width: 72, height: 72)
                        Image(systemName: "key.horizontal.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(Theme.accent.opacity(0.7))
                    }
                    Text("选择一个账号查看详情").font(.headline)
                    Text("密码采用按需解密机制，只有在你主动查看、复制或填充时才解密。")
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        .frame(maxWidth: 320)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .animation(Theme.springSnappy, value: model.selected)
    }

    private func shortcutHint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(key)
                .font(.caption2.weight(.semibold).monospaced())
                .padding(.horizontal, 5).padding(.vertical, 1.5)
                .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 4))
            Text(label)
        }
    }
}

struct SidebarNavItem: View {
    let title: String
    let icon: String
    var iconColor: Color? = nil
    let count: Int
    let active: Bool
    let namespace: Namespace.ID
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(active ? Theme.accent : (iconColor ?? .secondary))
                    .frame(width: 18)
                Text(title)
                    .font(.callout.weight(active ? .semibold : .regular))
                    .foregroundStyle(active ? Color.primary : Color.primary.opacity(0.85))
                Spacer()
                if count > 0 {
                    Text("\(count)")
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(active ? Theme.accent : .secondary)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(active ? Theme.accent.opacity(0.14) : Color.primary.opacity(0.06), in: Capsule())
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7.5)
            .background {
                if active {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.surface)
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.border, lineWidth: 0.8))
                        .shadow(color: Color.black.opacity(0.06), radius: 4, x: 0, y: 1)
                        .matchedGeometryEffect(id: "sidebar-pill", in: namespace)
                } else if hovered {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

struct SidebarToolItem: View {
    let title: String
    let icon: String
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(hovered ? Theme.accent : .secondary)
                    .frame(width: 18)
                Text(title)
                    .font(.callout)
                    .foregroundStyle(Color.primary.opacity(hovered ? 1.0 : 0.85))
                Spacer()
                if hovered {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(hovered ? Color.primary.opacity(0.05) : Color.clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.14), value: hovered)
        .onHover { hovered = $0 }
    }
}

struct AccountRowView: View {
    let entry: Entry
    let isSelected: Bool
    let onSelect: () -> Void
    let onDoubleClick: () -> Void
    let onCopyUser: () -> Void
    let onCopyPass: () -> Void
    @State private var hovered = false

    var body: some View {
        HStack(spacing: 11) {
            SiteIcon(entry: entry, size: 38)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(entry.title)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if entry.favorite {
                        Image(systemName: "star.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.orange)
                    }
                }
                Text(entry.username.isEmpty ? (Site.url(entry.url)?.host ?? "未设置账号") : entry.username)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if hovered {
                HStack(spacing: 2) {
                    if !entry.username.isEmpty {
                        Button(action: onCopyUser) { Image(systemName: "person.crop.circle") }
                            .buttonStyle(IconActionButtonStyle())
                            .help("快速复制账号")
                    }
                    Button(action: onCopyPass) { Image(systemName: "key.fill") }
                        .buttonStyle(IconActionButtonStyle())
                        .help("快速复制密码")
                }
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            } else if let host = Site.url(entry.url)?.host {
                Text(host)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .frame(maxWidth: 92, alignment: .trailing)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Theme.surface)
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.accent.opacity(0.45), lineWidth: 1.1))
                    .shadow(color: Theme.accent.opacity(0.10), radius: 6, x: 0, y: 2)
            } else if hovered {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Theme.surface.opacity(0.65))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: onDoubleClick)
        .onTapGesture(count: 1, perform: onSelect)
        .animation(.easeOut(duration: 0.14), value: hovered)
        .animation(Theme.springSnappy, value: isSelected)
        .onHover { hovered = $0 }
    }
}

struct SiteIcon: View {
    let entry: Entry
    var size: CGFloat = 40

    var body: some View {
        Group {
            if let data = entry.icon, let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(size * 0.16)
                    .frame(width: size, height: size)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).strokeBorder(Theme.border, lineWidth: 0.8))
            } else {
                Text(String(entry.title.prefix(1)).uppercased())
                    .font(.system(size: size * 0.44, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: size, height: size)
                    .background(Theme.iconGradient(for: entry.title + entry.url), in: RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).strokeBorder(Color.white.opacity(0.20), lineWidth: 0.8))
            }
        }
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
    @State private var starPop = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Hero Header
                HStack(alignment: .center, spacing: 16) {
                    SiteIcon(entry: entry, size: 58)
                        .shadow(color: Color.black.opacity(0.10), radius: 8, x: 0, y: 4)

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text(entry.title)
                                .font(.system(size: 26, weight: .bold, design: .rounded))
                                .textSelection(.enabled)
                            if entry.deleted {
                                Text("已移入回收站")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(Color.red.opacity(0.14), in: Capsule())
                                    .foregroundStyle(.red)
                            }
                        }
                        if let url = Site.url(entry.url), let host = url.host {
                            Button { NSWorkspace.shared.open(url) } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "globe").font(.caption)
                                    Text(host).font(.callout)
                                    Image(systemName: "arrow.up.right").font(.caption2)
                                }
                                .foregroundStyle(.secondary)
                            }.buttonStyle(.plain)
                        } else {
                            Text("未设置官网").font(.callout).foregroundStyle(.tertiary)
                        }
                    }

                    Spacer()

                    Button {
                        withAnimation(Theme.springSnappy) { starPop = true }
                        model.toggleFavorite(entry)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { starPop = false }
                    } label: {
                        Image(systemName: entry.favorite ? "star.fill" : "star")
                            .font(.system(size: 18))
                            .foregroundStyle(entry.favorite ? .orange : .secondary)
                            .scaleEffect(starPop ? 1.25 : 1.0)
                            .animation(Theme.springSnappy, value: starPop)
                    }
                    .buttonStyle(IconActionButtonStyle(active: entry.favorite))
                    .help(entry.favorite ? "取消收藏" : "收藏")
                }

                // Action Bar
                HStack(spacing: 10) {
                    Button {
                        model.perform { model.copy(try model.password(entry)) }
                        flashCopied("快速密码")
                    } label: {
                        Label(copied == "快速密码" ? "已复制密码" : "复制密码", systemImage: copied == "快速密码" ? "checkmark" : "key.fill")
                    }
                    .buttonStyle(PrimaryPillButtonStyle(compact: true))

                    Button { model.edit(entry) } label: {
                        Label("编辑", systemImage: "pencil")
                    }
                    .buttonStyle(SecondaryPillButtonStyle(compact: true))

                    if let url = Site.url(entry.url) {
                        Button { NSWorkspace.shared.open(url) } label: {
                            Label("打开官网", systemImage: "arrow.up.right.square")
                        }
                        .buttonStyle(SecondaryPillButtonStyle(compact: true))
                    }
                }

                // Credentials Card
                ElevatedCard(padding: 0, cornerRadius: 14) {
                    VStack(spacing: 0) {
                        DetailFieldRow(label: "账号", value: entry.username, isCopied: copied == "账号") {
                            model.copy(entry.username)
                            flashCopied("账号")
                        }

                        Divider().padding(.leading, 18)

                        // Password row
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text("密码").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                    Text(revealed ?? "••••••••••••••••")
                                        .font(.system(size: 15, weight: .medium, design: .monospaced))
                                        .textSelection(.enabled)
                                        .contentTransition(.opacity)
                                        .animation(.easeInOut(duration: 0.18), value: revealed != nil)
                                }
                                Spacer()
                                Button {
                                    model.perform {
                                        let next = revealed == nil ? try model.password(entry) : nil
                                        withAnimation(Theme.springSnappy) { revealed = next }
                                    }
                                } label: {
                                    Image(systemName: revealed == nil ? "eye" : "eye.slash")
                                }
                                .buttonStyle(IconActionButtonStyle(active: revealed != nil))
                                .help("显示 / 隐藏密码（20 秒后自动隐藏）")

                                Button {
                                    model.perform { model.copy(try model.password(entry)) }
                                    flashCopied("密码")
                                } label: {
                                    Image(systemName: copied == "密码" ? "checkmark" : "doc.on.doc")
                                }
                                .buttonStyle(IconActionButtonStyle(active: copied == "密码"))
                                .help("复制密码")
                            }
                            if let pwd = revealed {
                                StrengthMeterView(password: pwd)
                                    .transition(.opacity.combined(with: .move(edge: .top)))
                            }
                        }
                        .padding(18)

                        if !entry.url.isEmpty {
                            Divider().padding(.leading, 18)
                            DetailFieldRow(label: "官网地址", value: entry.url, isCopied: copied == "官网") {
                                model.copy(entry.url)
                                flashCopied("官网")
                            }
                        }
                    }
                }

                // Tags & Notes Card
                if !entry.tags.isEmpty || !entry.note.isEmpty {
                    ElevatedCard(padding: 18, cornerRadius: 14) {
                        VStack(alignment: .leading, spacing: 14) {
                            if !entry.tags.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("标签").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                    HStack(spacing: 7) {
                                        ForEach(entry.tags.split(separator: ","), id: \.self) { piece in
                                            let tag = piece.trimmingCharacters(in: .whitespaces)
                                            if !tag.isEmpty {
                                                Text(tag)
                                                    .font(.caption.weight(.medium))
                                                    .padding(.horizontal, 10).padding(.vertical, 4)
                                                    .background(Theme.accent.opacity(0.12), in: Capsule())
                                                    .foregroundStyle(Theme.accent)
                                            }
                                        }
                                    }
                                }
                            }
                            if !entry.tags.isEmpty && !entry.note.isEmpty { Divider() }
                            if !entry.note.isEmpty {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("备注").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                    Text(entry.note).font(.body).textSelection(.enabled).lineSpacing(5)
                                }
                            }
                        }
                    }
                }

                // Password History Card
                ElevatedCard(padding: 16, cornerRadius: 14) {
                    DisclosureGroup("密码历史（最多 5 次）", isExpanded: $historyExpanded) {
                        VStack(alignment: .leading, spacing: 10) {
                            if history.isEmpty {
                                Button("解锁查看历史密码") {
                                    model.perform {
                                        guard let v = model.vault else { throw VaultError.locked }
                                        history = try v.secret(for: entry).history
                                        if history.isEmpty { model.notify("该账号暂无历史密码记录") }
                                    }
                                }
                                .buttonStyle(SecondaryPillButtonStyle(compact: true))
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
                                        }
                                        .buttonStyle(IconActionButtonStyle(active: copied == "history-\(idx)"))
                                        .help("复制历史密码")
                                    }
                                    .padding(.vertical, 2)
                                }
                            }
                        }.padding(.top, 10)
                    }
                    .font(.callout.weight(.medium))
                }

                // Footer
                HStack(spacing: 10) {
                    Text("更新于 \(entry.modified.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    HStack(spacing: 6) {
                        Button { model.move(entry, by: -1) } label: { Image(systemName: "arrow.up") }
                            .buttonStyle(IconActionButtonStyle())
                            .help("手动上移")
                        Button { model.move(entry, by: 1) } label: { Image(systemName: "arrow.down") }
                            .buttonStyle(IconActionButtonStyle())
                            .help("手动下移")
                        Button(entry.deleted ? "恢复账号" : "移入回收站") { model.trash(entry) }
                            .buttonStyle(SecondaryPillButtonStyle(compact: true))
                        if entry.deleted {
                            Button("永久删除") { deleteConfirm = true }
                                .buttonStyle(SecondaryPillButtonStyle(compact: true, destructive: true))
                        }
                    }
                }
                .padding(.top, 4)
            }
            .padding(32)
        }
        .onDisappear { revealed = nil; history = [] }
        .onChange(of: historyExpanded) { _, expanded in if !expanded { history = [] } }
        .task(id: revealed) {
            guard revealed != nil else { return }
            do { try await Task.sleep(nanoseconds: 20_000_000_000) } catch { return }
            withAnimation(Theme.springSnappy) { revealed = nil }
        }
        .confirmationDialog("永久删除这个账号？历史备份中可能仍存在该记录。", isPresented: $deleteConfirm) {
            Button("永久删除", role: .destructive) {
                model.perform { try model.vault?.remove(entry.id); model.refresh() }
            }
        }
    }

    private func flashCopied(_ key: String) {
        withAnimation(Theme.springSnappy) { copied = key }
        Task {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if copied == key { withAnimation(Theme.springSnappy) { copied = nil } }
        }
    }
}

struct DetailFieldRow: View {
    let label: String
    let value: String
    let isCopied: Bool
    let onCopy: () -> Void
    @State private var hovered = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                Text(value.isEmpty ? "—" : value)
                    .font(.body)
                    .textSelection(.enabled)
            }
            Spacer()
            if !value.isEmpty {
                Button(action: onCopy) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(IconActionButtonStyle(active: isCopied))
                .help("复制\(label)")
            }
        }
        .padding(18)
        .background(hovered ? Color.primary.opacity(0.025) : Color.clear)
        .animation(.easeOut(duration: 0.14), value: hovered)
        .onHover { hovered = $0 }
    }
}

struct FullTableView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer().frame(height: 14)
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("账号整理").font(.system(size: 24, weight: .bold, design: .rounded))
                    Text("\(model.vault?.name ?? "") · \(model.filtered.count) 条 · 按你的顺序排列")
                        .font(.callout).foregroundStyle(.secondary)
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

                Button { withAnimation(Theme.springSmooth) { model.tableMode = false } } label: {
                    Label("三栏视图", systemImage: "sidebar.left")
                }.buttonStyle(SecondaryPillButtonStyle(compact: true))

                Button { model.edit() } label: {
                    Label("新建账号", systemImage: "plus")
                }.buttonStyle(PrimaryPillButtonStyle(compact: true))
            }

            ModernSearchField(placeholder: "搜索网站、账号、网址、标签或备注", text: $model.query)

            Table(model.filtered, selection: $model.selected) {
                TableColumn("网站") { entry in
                    HStack(spacing: 8) {
                        SiteIcon(entry: entry, size: 22)
                        Text(entry.title).font(.callout.weight(.medium)).lineLimit(1)
                        if entry.favorite { Image(systemName: "star.fill").font(.caption2).foregroundStyle(.orange) }
                    }
                }.width(min: 160, ideal: 210)
                TableColumn("账号", value: \.username).width(min: 160, ideal: 220)
                TableColumn("官网", value: \.url).width(min: 180, ideal: 250)
                TableColumn("标签", value: \.tags).width(min: 90, ideal: 130)
                TableColumn("备注", value: \.note)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.border, lineWidth: 0.9))

            HStack(spacing: 8) {
                Button("导入 CSV…") { model.pickImport() }.buttonStyle(SecondaryPillButtonStyle(compact: true))
                Divider().frame(height: 16)
                Button("编辑") { if let e = model.current { model.edit(e) } }
                    .buttonStyle(SecondaryPillButtonStyle(compact: true)).disabled(model.current == nil)
                Button("复制账号") { if let e = model.current { model.copy(e.username) } }
                    .buttonStyle(SecondaryPillButtonStyle(compact: true)).disabled(model.current == nil || model.current?.username.isEmpty == true)
                Button("复制密码") { if let e = model.current { model.perform { model.copy(try model.password(e)) } } }
                    .buttonStyle(PrimaryPillButtonStyle(compact: true)).disabled(model.current == nil)
                Divider().frame(height: 16)
                Button { if let e = model.current { model.move(e, by: -1) } } label: { Image(systemName: "arrow.up") }
                    .buttonStyle(IconActionButtonStyle()).disabled(model.current == nil).help("上移")
                Button { if let e = model.current { model.move(e, by: 1) } } label: { Image(systemName: "arrow.down") }
                    .buttonStyle(IconActionButtonStyle()).disabled(model.current == nil).help("下移")
                Button(model.current?.deleted == true ? "恢复" : "移入回收站") { if let e = model.current { model.trash(e) } }
                    .buttonStyle(SecondaryPillButtonStyle(compact: true)).disabled(model.current == nil)
                Spacer()
                Text(model.status).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 26)
        .padding(.bottom, 20)
        .background(Theme.canvas)
    }
}
