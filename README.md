# Account Native

一个面向 Apple Silicon 的原生离线密码管理器。保留账号表整理、手动排序与浏览器 CSV 迁移，把个人、工作等身份放进独立加密密码库。联网只发生在你主动获取官网图标、测试 WebDAV 或操作远程备份时。

> 本分支为独立原生 macOS 实现，不依赖旧版 Python 工具与早期 `account-mac/`。当前交付为本机临时签名版本，尚未进行 Developer ID 公证或第三方安全审计。

![主窗口，使用合成演示数据](docs/screenshots/main.png)

## 安装与启动

要求 **Apple Silicon Mac、macOS 14 或更新版本**。运行不需要 Python、Node、Homebrew 或额外数据库。

1. 解压 `dist/Account-Native-arm64.zip`。
2. 将 `Account Native.app` 放到固定位置，例如“应用程序”。
3. 打开应用，创建密码库，并设置至少 8 位、包含字母和数字的主密码。没有默认密码。
4. 已有数据可在解锁后，从左下角“导入”选择 CSV 或旧版数据库。

本机临时签名不等于 Apple 公证。从其他机器下载的构建可能被 Gatekeeper 拦截；正式分发应按 [发布说明](docs/RELEASE.md) 使用 Developer ID 签名并公证，不建议关闭系统安全检查。

![锁定与新建入口](docs/screenshots/locked.png)

## 功能

| 能力 | 使用方式 |
|---|---|
| 原生三栏与表格 | 三栏查看详情，表格集中整理网站、账号、网址、标签和备注 |
| 独立身份 | 每个密码库有独立主密码与数据密钥；锁定后切换 |
| 账号管理 | 添加、编辑、搜索、收藏、标签、备注、上移／下移 |
| 回收站与历史 | 恢复删除的账号；最多保存 5 次旧密码；可永久删除当前记录 |
| 密码生成 | 系统安全随机源、8–128 字符、字符类型选择、排除部分易混淆字符 |
| 离线检查 | 检查短密码与重复密码，不联网查询泄露数据库 |
| 浏览器数据迁移 | Chrome／Edge 表头、旧版中文 CSV；预览、去重、错误报告、一次性提交 |
| 旧数据库迁移 | Python ECB 格式和 Swift 雏形 GCM 格式；旧文件只读 |
| 官网图标 | 主动获取同站图标、手动选图、首字母回退；保存后随密码库加密 |
| 自动锁定 | 闲置、系统锁屏、睡眠、快捷键；清理解锁会话 |
| 剪贴板保护 | 标记敏感和临时内容；到期只清除未被替换的本应用内容 |
| Touch ID | 可选设备快捷解锁；需设备生物识别与有效应用签名支持 |
| 本地加密备份 | 独立备份口令；恢复到新密码库，不覆盖原库 |
| 坚果云／WebDAV | 手动上传、下载校验、版本列表、按库保留版本与恢复 |
| Chrome／Edge 填充 | 随附扩展和原生桥接；精确 HTTPS 域名、本机逐次确认 |
| 桌面辅助填充 | ⌃⌥Space 唤起，选择账号后输入账号、Tab、密码；需要辅助功能权限 |

多身份不是企业 RBAC。同一 macOS 用户内，不提供“管理员不可看密码但能任意重置”“只读用户绝不能复制”等虚假隔离承诺。互不信任的使用者应使用不同 macOS 用户。

![表格整理](docs/screenshots/table.png)

## 浏览器填充

推荐使用应用内向导：解锁后打开左侧“连接与权限”，选 Chrome 或 Edge，点击“配置并显示扩展文件夹”，再打开扩展管理页，以开发者模式加载刚显示的文件夹。两个浏览器使用同一套代码和固定开发模式 ID，但通信清单分别注册。应用已经内置扩展资源；以下命令行步骤保留给开发者。


1. 先把应用放在固定位置。
2. 在 Chrome 的扩展管理页开启开发者模式，选择“加载已解压的扩展程序”，选择本目录的 `browser-extension/`。Edge 操作相同。
3. 复制扩展 ID，在终端执行一次：

```bash
python3 scripts/install-browser.py \
  --app "/Applications/Account Native.app" \
  --extension-id "替换为32位扩展ID" \
  --browser chrome
```

Edge 使用 `--browser edge`。脚本只注册 Native Messaging 清单，不读取浏览器密码数据库。移动应用后需要重新注册。

4. 解锁密码库，在设置中启用“允许 Chrome / Edge 请求填充”。此开关每次启动默认关闭。
5. 打开匹配的 HTTPS 登录页面，点击扩展，再到 Mac 应用确认本次填充。

仅填充选中的一条账号，不自动提交。域名及端口精确匹配，不自动放宽到子域；需要时为对应登录域名建立记录。跨域 iframe、多密码框、不可识别输入框会拒绝。分步登录可在下一步再次触发。

Safari 的系统 Credential Provider **尚未交付**，不能将 Chromium 扩展安装步骤用于 Safari。相关扩展需要完整 Xcode、签名 entitlement 与系统集成验证。桌面 Auto-Type 是有权限和兼容性限制的辅助功能，不保证所有应用可用，也不代替浏览器域名验证。

## 手动加密备份

![备份配置](docs/screenshots/backup.png)

**本地：**打开“手动备份”，输入并确认独立备份口令，选择“保存加密备份到本地”。备份包含完整账号、回收站、图标与密码历史。

**坚果云：**

1. 在坚果云网页的“账户信息 → 安全选项 → 第三方应用管理”创建应用密码。
2. 服务器填写 `https://dav.jianguoyun.com/dav/`，填写坚果云账号及第三方应用密码。
3. 为当前身份使用独立目录；保存配置，点击“测试连接”。
4. 输入备份口令，点击“加密并上传”。应用会下载刚上传的文件并校验，成功后才标记完成。
5. 可选启用旧版本清理；只处理当前密码库前缀的备份，且只在上传校验成功后执行。

应用密码与备份口令只用于本次操作，不写入配置，不上传口令。服务器能看到文件大小、标识与上传时间。配置中的服务器、账号、目录不是加密存储，不能在目录名称里放密码。

**恢复：**选择本地备份，或“查看远程版本 → 下载恢复”，输入该备份的口令。验证成功后恢复为独立密码库，暂用备份口令解锁，可立即修改主密码。恢复不依赖旧设备 Keychain。旧库不会被覆盖。

口令忘记后没有云端重置途径。请在另一个安全位置保存备份口令，并实际演练恢复。更改主密码或轮换数据密钥不会撤销旧备份；旧备份必须单独管理。

## 旧项目迁移与 CSV

- 先新建密码库，再选择“导入 → 旧版数据库”。
- Python 版通常选择 `dao/sql/account.db` 与 `resource/aesKey`；Swift 雏形选择其对应文件。
- 两种格式不能互换。选择正确格式后预览，核对账号再确认导入。
- 保留原账号、网址、备注、时间、活动记录顺序及删除状态。旧用户登录表不迁移为新密码库的主密码。
- 解密失败则中止读取，不用空密码替代，也不输出明文临时 CSV。ECB 旧库本身没有认证标签，无法证明它过去未被修改。
- CSV 按表头识别，支持引号、逗号、BOM 和字段内换行；不符列数的行会明确提示。
- 默认跳过网址和账号完全一致的记录，也可关闭去重将冲突保留为独立记录。
- 明文 CSV 导出需要再次验证主密码。CSV 会保留原始字段（包括可能被电子表格解释为公式的内容），应作为迁移文件处理，不建议直接在电子表格中打开，更不能当作安全备份。

## 安全与数据位置

- Argon2id v19：默认 64 MiB、3 次迭代、4 lanes；使用官方 C 参考实现。
- 随机 256 位数据密钥；主密码派生密钥仅用于加密封装数据密钥。
- AES-256-GCM 加密完整内容；密码及历史另行封装，在读取列表时不解密密码。
- 随机 nonce；格式、密码库标识、KDF 参数及记录标识绑定到认证上下文。
- 同目录临时文件、`0600` 文件权限、写入同步、原子替换和并发冲突检查。
- 新库采用完整加密文件，不使用明文 SQLite 索引或数据库日志。最大文件 64 MB，适合个人小型密码库。
- 改主密码重新封装密钥；可同时轮换数据密钥，轮换后需重新启用 Touch ID。

默认数据目录：

```text
~/Library/Application Support/AccountNative/
```

密码库为 `.accountvault`。身份显示名称、界面偏好和 WebDAV 非秘密配置单独保存在本机，锁定页可以显示身份名称；不要把敏感信息用作身份名称。密码库内部的名称与记录仍加密。

应用不包含遥测、后台云同步或自动更新检查。解锁后的内存、填充目标页面和系统剪贴板仍是安全边界，无法抵御已控制系统的恶意软件。普通文件删除不保证 SSD、快照及历史备份上的物理擦除。完整说明见 [SECURITY.md](docs/SECURITY.md)。

![深色模式](docs/screenshots/dark.png)

## 快捷键

| 操作 | 快捷键 |
|---|---|
| 新建账号 | ⌘N |
| 应用内快速查找 | ⌘K |
| 全局快速查找 | ⌃⌥Space |
| 立即锁定 | ⇧⌘L |
| 设置 | ⌘, |

## 构建与验证

```bash
./scripts/build.sh release
```

构建脚本使用本机 SDK，运行核心测试、创建 `.app`、临时签名、检查 30 MiB 体积预算与敏感文件混入，并生成 ZIP。本次 CLT 27 缺少 SwiftUI 宏插件，脚本优先使用已安装的 26.5 SDK；可通过 `ACCOUNT_SDK` 指定路径。

使用独立可执行测试程序，不依赖本机缺失的 XCTest 框架。查看 [验证报告](docs/VALIDATION.md) 区分实际通过、模拟传输验证与尚未验证的部分。

浏览器 DOM 测试需要 Node 与 Playwright（仅开发测试需要）：

```bash
ACCOUNT_PLAYWRIGHT=/absolute/path/to/playwright node scripts/test-browser.cjs
```

合成演示与应用自测：

```bash
"dist/Account Native.app/Contents/MacOS/AccountNative" \
  --demo --data-dir /tmp/account-native-demo --ui-self-test
```

演示模式必须显式指定独立数据目录，使用公开演示口令 `demo-only passphrase 123`。**不要向演示库保存真实账号。** README 图片均来自该模式的实际应用窗口。

## 目录

```text
Sources/VaultCore/       加密、密码库、迁移、CSV、WebDAV
Sources/AccountNative/   SwiftUI 界面、系统集成、本机桥接
Sources/AccountBridge/   浏览器 Native Messaging 可执行程序
Sources/CArgon2/         官方 Argon2 C 源码
Tests/VaultCoreTests/    可执行自动测试
browser-extension/      Chromium MV3 扩展
scripts/                构建、安装与测试脚本
docs/                   截图、安全设计、发布与验证报告
```

Argon2 源码来自 [官方仓库 20190702 标签](https://github.com/P-H-C/phc-winner-argon2/tree/20190702)，许可见 [ARGON2-LICENSE](docs/ARGON2-LICENSE)。参考 [RFC 9106](https://datatracker.ietf.org/doc/html/rfc9106)、[Chrome Native Messaging](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging)、[KeePassXC 官方指南](https://keepassxc.org/docs/KeePassXC_UserGuide) 和 [坚果云 WebDAV 配置](https://help.jianguoyun.com/?p=2064)。这些项目没有为本工具提供安全背书。
