import SwiftUI
import VaultCore

enum Theme {
    static let accent = Color(nsColor:NSColor(name:nil) { appearance in
        appearance.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua ? NSColor(calibratedRed:0.46,green:0.8,blue:0.65,alpha:1) : NSColor(calibratedRed:0.12,green:0.46,blue:0.37,alpha:1)
    })
}
@main struct AccountNativeApp: App {
    @StateObject private var model = AppModel()
    var body: some Scene {
        WindowGroup("Account Native") {
            RootView().environmentObject(model).tint(Theme.accent)
                .frame(minWidth: 1020, minHeight: 680)
                .background(Color(nsColor:.windowBackgroundColor))
                .onAppear { NSApplication.shared.setActivationPolicy(.regular); NSApplication.shared.activate(ignoringOtherApps: true); Runtime.shared.start(model) }
        }
        .commands {
            CommandGroup(replacing: .newItem) { Button("新建账号") { model.edit() }.keyboardShortcut("n").disabled(!model.unlocked) }
            CommandMenu("密码库") {
                Button("立即锁定") { model.lock() }.keyboardShortcut("l", modifiers: [.command,.shift])
                Button("快速查找") { model.quick.toggle() }.keyboardShortcut("k")
                Divider()
                Button("导入 CSV…") { model.pickImport() }.disabled(!model.unlocked)
                Button("导出 CSV…") { model.exportCSV() }.disabled(!model.unlocked)
                Button("备份中心…") { model.sheet = .backup }.disabled(!model.unlocked)
            }
            CommandGroup(replacing: .appSettings) { Button("设置…") { model.sheet = .settings }.keyboardShortcut(",").disabled(!model.unlocked) }
        }
        MenuBarExtra("Account Native", systemImage: model.unlocked ? "lock.open" : "lock") {
            Button("打开密码库") { NSApp.activate(ignoringOtherApps: true); (NSApp.mainWindow ?? NSApp.windows.first { $0.canBecomeKey })?.makeKeyAndOrderFront(nil) }
            Button("快速查找") { NSApp.activate(ignoringOtherApps: true); (NSApp.mainWindow ?? NSApp.windows.first { $0.canBecomeKey })?.makeKeyAndOrderFront(nil); model.quick = true }.disabled(!model.unlocked)
            Button("锁定") { model.lock() }.disabled(!model.unlocked)
            Divider(); Button("退出") { model.lock(); NSApp.terminate(nil) }
        }
    }
}
struct RootView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        Group { if model.unlocked { WorkspaceView() } else { UnlockView() } }
            .overlay { if model.busy { ZStack { Color.black.opacity(0.12); ProgressView("正在安全处理…").padding(30).background(.regularMaterial, in: RoundedRectangle(cornerRadius:16)) } } }
            .alert("操作未完成", isPresented: Binding(get:{ model.error != nil }, set:{ if !$0 { model.error = nil } })) { Button("知道了") { model.error = nil } } message: { Text(model.error ?? "") }
            .sheet(item: $model.sheet, onDismiss: { model.editing = nil; if model.sheet == nil { model.imports = ImportResult() } }) { sheet in
                Group { switch sheet {
                case .integrations: IntegrationView()
                case .create: CreateView()
                case .edit: EditView(entry: model.editing)
                case .generator: GeneratorView()
                case .backup: BackupView()
                case .settings: SettingsView()
                case .importer: ImportView()
                case .legacy: LegacyView()
                case .changePassword: ChangePasswordView()
                }}.environmentObject(model)
            }
            .sheet(isPresented: $model.quick) { QuickView().environmentObject(model) }
    }
}
struct UnlockView: View {
    @EnvironmentObject var model: AppModel
    @State private var password = ""
    var body: some View {
        HStack(spacing:0) {
            VStack(alignment:.leading,spacing:24) {
                Image(systemName:"square.stack.3d.up.fill").font(.system(size:38,weight:.light)) .foregroundStyle(.tint)
                Text("账号井然有序。\n隐私留在本机。").font(.system(size:34,weight:.semibold)).lineSpacing(7)
                Text("Account Native").font(.title3).foregroundStyle(.secondary)
                Spacer()
                Label("离线密码库",systemImage:"internaldrive").font(.headline)
                Text("整理个人与工作账号，按自己的顺序保存。\n只有你主动操作时，才获取图标或上传备份。").foregroundStyle(.secondary).lineSpacing(5)
            }.padding(48).frame(maxWidth:.infinity,maxHeight:.infinity).background(Color(nsColor:.controlBackgroundColor))
            VStack(alignment:.leading,spacing:20) {
                Text(model.files.isEmpty ? "建立你的第一个密码库" : "欢迎回来").font(.title.bold())
                Text("每个身份独立加密，主密码不会上传。").foregroundStyle(.secondary)
                if !model.files.isEmpty {
                    Picker("密码库",selection:Binding<String>(get:{ model.selectedFile?.lastPathComponent ?? "" },set:{ name in model.selectedFile = model.files.first { $0.lastPathComponent == name } })) {
                        ForEach(model.files,id:\.self) { file in Text(model.aliases[file.lastPathComponent] ?? String(file.deletingPathExtension().lastPathComponent.prefix(8))).tag(file.lastPathComponent) }
                    }
                    SecureField("输入主密码",text:$password).textFieldStyle(.roundedBorder).onSubmit { model.unlock(password:password); password = "" }
                    Button("解锁密码库") { model.unlock(password:password); password = "" }.buttonStyle(.borderedProminent).controlSize(.large).disabled(password.isEmpty || model.busy)
                    Button { model.unlockTouchID() } label: { Label("使用 Touch ID",systemImage:"touchid") }.buttonStyle(.plain).disabled(model.busy)
                    Divider().padding(.vertical,8)
                }
                VStack(alignment:.leading,spacing:10) {
                    Button("新建独立密码库…") { model.sheet = .create }.buttonStyle(.borderedProminent).controlSize(.large).disabled(model.busy)
                    Button("从加密备份恢复…") { model.restore() }.buttonStyle(.bordered).disabled(model.busy)
                }.padding(.top,4)
                Text("忘记主密码时，只能使用可解锁的设备或备份。\n没有默认密码，也没有服务器重置入口。").font(.caption).foregroundStyle(.secondary).padding(.top,12)
            }.padding(48).frame(width:430)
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
            VStack(alignment:.leading,spacing:0) {
                HStack { Image(systemName:"lock.shield.fill").foregroundStyle(.tint); VStack(alignment:.leading) { Text(model.vault?.name ?? "密码库").font(.headline); Text("独立身份 · 本机").font(.caption).foregroundStyle(.secondary) } }.padding(20)
                List(selection:$model.collection) {
                    Section("账号整理") {
                        Label("全部账号",systemImage:"rectangle.stack").tag("全部账号")
                        Label("收藏",systemImage:"star").tag("收藏")
                        Label("回收站",systemImage:"trash").tag("回收站")
                    }
                    Section("工具") {
                        Button { model.sheet = .integrations } label: { Label("连接与权限",systemImage:"puzzlepiece.extension") }.buttonStyle(.plain)
                        Button { model.sheet = .generator } label: { Label("密码生成器",systemImage:"wand.and.stars") }.buttonStyle(.plain)
                        Button { model.sheet = .backup } label: { Label("手动备份",systemImage:"externaldrive.badge.timemachine") }.buttonStyle(.plain)
                        Button { model.sheet = .settings } label: { Label("设置",systemImage:"slider.horizontal.3") }.buttonStyle(.plain)
                    }
                }.listStyle(.sidebar)
                VStack(alignment:.leading,spacing:12) {
                    Label("离线优先",systemImage:"network.slash").font(.caption).foregroundStyle(.secondary)
                    Button { model.lock() } label: { Label("锁定 / 切换身份",systemImage:"lock") }.buttonStyle(.plain)
                }.padding(20).padding(.bottom,26)
            }.navigationSplitViewColumnWidth(min:190,ideal:210,max:250)
        } content: {
            VStack(spacing:0) {
                HStack { Text(model.collection).font(.title2.bold()); Spacer(); Text("\(model.filtered.count)").foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText()).animation(.default,value:model.filtered.count) }.padding([.horizontal,.top],20).padding(.bottom,12)
                HStack(spacing:6) {
                    Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                    TextField("搜索网站、账号、标签或备注",text:$model.query).textFieldStyle(.plain)
                    if !model.query.isEmpty { Button { model.query = "" } label: { Image(systemName:"xmark.circle.fill").foregroundStyle(.tertiary) }.buttonStyle(.plain).help("清空搜索") }
                }.padding(.horizontal,8).padding(.vertical,5).background(Color(nsColor:.controlBackgroundColor),in:RoundedRectangle(cornerRadius:8)).overlay(RoundedRectangle(cornerRadius:8).stroke(.quaternary)).padding(.horizontal,16).padding(.bottom,12)
                if model.filtered.isEmpty {
                    ContentUnavailableView {
                        Label(model.query.isEmpty ? "这里还没有账号" : "没有匹配的账号",systemImage:"rectangle.stack")
                    } description: {
                        Text(model.query.isEmpty ? "添加账号，或导入已有的浏览器密码。" : "试试其他名称、网址或标签。")
                    } actions: {
                        if model.query.isEmpty {
                            VStack(spacing:10) {
                                Button("新建账号") { model.edit() }.buttonStyle(.borderedProminent)
                                Button("导入 CSV 文件…") { model.pickImport() }
                                Button("导入旧版数据库…") { model.sheet = .legacy }
                            }.padding(.top,6)
                        }
                    }.frame(maxWidth:.infinity,maxHeight:.infinity)
                } else {
                    List(model.filtered,selection:$model.selected) { entry in
                        HStack(spacing:12) {
                            SiteIcon(entry:entry)
                            VStack(alignment:.leading,spacing:5) { Text(entry.title).font(.headline).lineLimit(1); Text(entry.username.isEmpty ? "未设置账号" : entry.username).font(.callout).foregroundStyle(.secondary).lineLimit(1) }
                            Spacer(); if entry.favorite { Image(systemName:"star.fill").font(.caption).foregroundStyle(.orange) }
                        }.padding(.vertical,7).tag(entry.id)
                            .onTapGesture(count:2) { if !entry.deleted { model.edit(entry) } }
                            .contextMenu { Button("编辑") { model.edit(entry) }; Button(entry.favorite ? "取消收藏" : "收藏") { model.toggleFavorite(entry) }; Button("打开官网") { if let url = Site.url(entry.url) { NSWorkspace.shared.open(url) } }.disabled(Site.url(entry.url) == nil); Button("上移") { model.move(entry,by:-1) }; Button("下移") { model.move(entry,by:1) }; Button(entry.deleted ? "恢复" : "移入回收站") { model.trash(entry) } }
                    }.listStyle(.inset)
                }
                Divider()
                HStack { Menu { Button("CSV 文件…") { model.pickImport() }; Button("旧版数据库…") { model.sheet = .legacy } } label: { Label("导入",systemImage:"square.and.arrow.down") }.fixedSize().padding(.horizontal,6); Spacer(); Button { model.tableMode.toggle() } label: { Image(systemName:model.tableMode ? "list.bullet" : "tablecells") }.help("切换列表 / 表格") }.padding(12).padding(.bottom,26)
            }.navigationSplitViewColumnWidth(min:280,ideal:350,max:550)
        } detail: {
            if let entry = model.current { DetailView(entry:entry).id(entry.id) }
            else { ContentUnavailableView("选择一个账号",systemImage:"key.horizontal",description:Text("密码只有在查看、复制或填充时才解密。")) }
        }
        .navigationTitle("Account Native")
        .toolbar {
            ToolbarItemGroup { Button { model.quick = true } label: { Label("快速查找",systemImage:"magnifyingglass") }; Button { model.edit() } label: { Label("新建账号",systemImage:"plus") }; Button { model.lock() } label: { Label("锁定",systemImage:"lock") } }
        }
        .safeAreaInset(edge:.bottom,spacing:0) { HStack { Image(systemName:"checkmark.shield"); Text(model.status).lineLimit(1); Spacer(); Text("⌘K 快速查找").foregroundStyle(.secondary) }.font(.caption).padding(.horizontal,16).padding(.vertical,8).background(.bar) }
    }
}
struct SiteIcon: View {
    let entry: Entry
    var body: some View {
        Group {
            if let data = entry.icon, let image = NSImage(data:data) { Image(nsImage:image).resizable().scaledToFit().padding(7) }
            else { Text(String(entry.title.prefix(1)).uppercased()).font(.system(size:19,weight:.semibold)).foregroundStyle(.tint) }
        }.frame(width:42,height:42).background(Theme.accent.opacity(0.09),in:RoundedRectangle(cornerRadius:10))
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
            VStack(alignment:.leading,spacing:26) {
                HStack(alignment:.top) {
                    SiteIcon(entry:entry)
                    VStack(alignment:.leading,spacing:5) { Text(entry.title).font(.title.bold()).textSelection(.enabled); Text(Site.url(entry.url)?.host ?? "未设置官网").foregroundStyle(.secondary) }
                    Spacer()
                    Button { model.toggleFavorite(entry) } label: { Image(systemName:entry.favorite ? "star.fill" : "star") }.buttonStyle(.plain).help("收藏")
                }
                HStack { Button("编辑账号") { model.edit(entry) }.buttonStyle(.borderedProminent); if let url = Site.url(entry.url) { Button("打开官网") { NSWorkspace.shared.open(url) } } }
                Divider()
                field("账号",value:entry.username) { model.copy(entry.username) }
                VStack(alignment:.leading,spacing:9) {
                    Text("密码").font(.caption).foregroundStyle(.secondary)
                    HStack { Text(revealed ?? "••••••••••••••••").font(.system(.body,design:.monospaced)); Spacer(); Button { model.perform { revealed = revealed == nil ? try model.password(entry) : nil } } label: { Image(systemName:revealed == nil ? "eye" : "eye.slash") }.help("显示 / 隐藏密码"); Button { model.perform { model.copy(try model.password(entry)) }; copied = "密码"; Task { try? await Task.sleep(nanoseconds:1_200_000_000); if copied == "密码" { copied = nil } } } label: { Image(systemName:copied == "密码" ? "checkmark" : "doc.on.doc").foregroundStyle(copied == "密码" ? Theme.accent : Color.secondary) }.help("复制密码") }.buttonStyle(.borderless)
                }
                if !entry.url.isEmpty { field("官网",value:entry.url) { model.copy(entry.url) } }
                if !entry.tags.isEmpty { VStack(alignment:.leading,spacing:8) { Text("标签").font(.caption).foregroundStyle(.secondary)
                    HStack(spacing:6) { ForEach(entry.tags.split(separator:","),id:\.self) { piece in
                        let tag = piece.trimmingCharacters(in:.whitespaces)
                        if !tag.isEmpty { Text(tag).font(.caption).padding(.horizontal,9).padding(.vertical,3).background(Theme.accent.opacity(0.12),in:Capsule()) }
                    } }.padding(.top,2) } }
                if !entry.note.isEmpty { VStack(alignment:.leading,spacing:8) { Text("备注").font(.caption).foregroundStyle(.secondary); Text(entry.note).textSelection(.enabled).lineSpacing(5) } }
                DisclosureGroup("密码历史（最多 5 次）",isExpanded:$historyExpanded) {
                    VStack(alignment:.leading,spacing:8) {
                        Button("查看历史密码") { model.perform { guard let v = model.vault else { throw VaultError.locked }; history = try v.secret(for:entry).history } }
                        ForEach(Array(history.enumerated()),id:\.offset) { _, value in Text(value).font(.system(.callout,design:.monospaced)).textSelection(.enabled) }
                    }.padding(.top,8)
                }
                Divider()
                Text("更新于 \(entry.modified.formatted(date:.abbreviated,time:.shortened))").font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button(entry.deleted ? "恢复账号" : "移入回收站") { model.trash(entry) }
                    if entry.deleted { Button("永久删除",role:.destructive) { deleteConfirm = true } }
                    Spacer()
                    Button { model.move(entry,by:-1) } label: { Image(systemName:"arrow.up") }.help("手动上移")
                    Button { model.move(entry,by:1) } label: { Image(systemName:"arrow.down") }.help("手动下移")
                }
            }.padding(30)
        }
        .onDisappear { revealed = nil; history = [] }
        .onChange(of:historyExpanded) { _, expanded in if !expanded { history = [] } }
        .task(id:revealed) { guard revealed != nil else { return }; do { try await Task.sleep(nanoseconds:20_000_000_000) } catch { return }; revealed = nil }
        .confirmationDialog("永久删除这个账号？历史备份中可能仍存在该记录。",isPresented:$deleteConfirm) { Button("永久删除",role:.destructive) { model.perform { try model.vault?.remove(entry.id); model.refresh() } } }
    }
    func field(_ name:String,value:String,copy:@escaping ()->Void) -> some View {
        VStack(alignment:.leading,spacing:9) { Text(name).font(.caption).foregroundStyle(.secondary); HStack { Text(value.isEmpty ? "—" : value).textSelection(.enabled); Spacer(); Button(action:{ copy(); copied = name; Task { try? await Task.sleep(nanoseconds:1_200_000_000); if copied == name { copied = nil } } }) { Image(systemName:copied == name ? "checkmark" : "doc.on.doc").foregroundStyle(copied == name ? Theme.accent : Color.secondary) }.buttonStyle(.borderless).help("复制\(name)") } }
    }
}

struct FullTableView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            HStack { VStack(alignment:.leading,spacing:5) { Text("账号整理").font(.title.bold()); Text("\(model.vault?.name ?? "") · \(model.filtered.count) 条 · 按你的顺序排列").foregroundStyle(.secondary) }; Spacer(); Button("返回三栏视图") { model.tableMode = false }; Button("新建账号") { model.edit() }.buttonStyle(.borderedProminent) }
            TextField("搜索网站、账号、网址或备注",text:$model.query).textFieldStyle(.roundedBorder)
            Table(model.filtered,selection:$model.selected) {
                TableColumn("网站",value:\.title).width(min:140,ideal:180)
                TableColumn("账号",value:\.username).width(min:160,ideal:220)
                TableColumn("官网",value:\.url).width(min:180,ideal:250)
                TableColumn("标签",value:\.tags).width(min:80,ideal:120)
                TableColumn("备注",value:\.note)
            }
            HStack {
                Button("导入 CSV…") { model.pickImport() }
                Button("编辑") { if let e = model.current { model.edit(e) } }.disabled(model.current == nil)
                Button("上移") { if let e = model.current { model.move(e,by:-1) } }.disabled(model.current == nil)
                Button("下移") { if let e = model.current { model.move(e,by:1) } }.disabled(model.current == nil)
                Spacer(); Text(model.status).font(.caption).foregroundStyle(.secondary)
            }
        }.padding(24).navigationTitle("Account Native")
    }
}
