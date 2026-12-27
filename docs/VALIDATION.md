# 验证报告

日期：2026-09-05。所有测试使用合成数据，没有读取现有项目的真实账号或密钥。上层代码保持原样，只新增 `account-native/`。

## 已通过

### Release 与核心自动测试：13 组

通过 `scripts/build.sh release` 构建并运行实际可执行测试：

1. 完整数据密钥轮换，新密钥可读，旧设备密钥不可读。
2. 官方 Argon2id 固定测试向量。
3. 过期实例写入拒绝、0600 文件权限、截断文件拒绝。
4. 批量去重导入、恢复密码历史与回收站。
5. 精确域名、协议和端口匹配，WebDAV 路径与内网地址拒绝。
6. Python 与 Swift 两种旧格式迁移、时间保留、原数据库字节不变。
7. 加密往返、文件不含账号明文、锁定后不可读。
8. 内容篡改与文件头标识修改被拒绝。
9. 主密码修改、独立备份口令与多库密钥隔离。
10. 密码历史与手动排序。
11. CSV 引号、中文、逗号、换行、首部 BOM、密码中的 BOM 保留、畸形输入。
12. KDF 资源上限与密码生成规则。
13. WebDAV 传输模拟：上传、下载校验、恢复、按库保留、校验失败、网络中断。

第 13 项使用可注入模拟传输，实际执行备份加密、协议调用序列、校验和恢复；没有冒充真实坚果云服务测试。

### 实际 Chrome DOM 集成测试：8 个场景

隔离临时 Chrome 配置，通过 Playwright 打开路由到合成 HTML 的 HTTPS 页面，执行扩展实际后台代码与页面注入函数：

- 常规登录填充，不提交表单。
- 分步登录的账号阶段。
- 多个密码框拒绝。
- 隐藏输入框拒绝。
- 透明父元素内的输入框拒绝。
- nonce 不匹配拒绝。
- 页面跳转后拒绝。
- 原生端锁定响应处理。

这一层模拟原生消息端，没有把测试扩展注册到你的日常浏览器。

### 实际本机通信：4 个场景

使用签名后的真实 `AccountBridge` 与演示应用的 Unix socket：

- 锁定应用拒绝返回凭据。
- 重复 nonce 拒绝。
- 无效请求拒绝。
- 其他同用户进程直接访问 socket 被拒绝。

### 应用自测与界面

实际启动 `.app`，通过其真实 AppModel 工作流执行新建、搜索、收藏、回收站、恢复、删除、锁定与重开。真实窗口截图检查覆盖三栏、全宽表格、备份、设置、深色及锁定页面。修复了首轮底部操作遮挡和锁定页身份选择显示问题。

这是应用内工作流测试及真实窗口视觉验证，不是声称完成了全部外部点击式 UI 自动化。

### 安装包检查

- Release `.app` 约 2.26 MiB，远低于 30 MiB 预算；ZIP 约 0.8 MiB，以生成文件实际大小为准。
- arm64 原生可执行文件。
- `codesign --verify --deep --strict` 通过（临时签名）。
- 安装包不含数据库、密钥、日志、旧项目源码或 Python／浏览器运行时。

## 未通过完整环境验收的部分

| 项目 | 当前状态与原因 |
|---|---|
| 原生确认后成功返回凭据的外部点击测试 | 测试脚本已提供；macOS 返回 `osascript 不允许辅助访问 (-1719)`，无法自动点击本机确认按钮。拒绝路径已真实验证 |
| 桌面 Auto-Type | 代码已构建，包含前台进程、焦点与安全密码框检查；系统辅助功能授权下的实际输入仍待验证 |
| Touch ID | Keychain + biometryCurrentSet 实现已构建；没有自动替用户完成生物识别和设备授权 |
| 真实坚果云 | 没有提供测试账户及应用密码，未执行真实上传／恢复；协议及失败流程通过模拟传输验证 |
| 浏览器安装态完整链路 | DOM 与原生端分别验证；未注册到用户日常 Chrome／Edge，不宣称已通过所有站点 |
| 图标真实站点兼容性 | 地址限制与图片处理代码已构建；未做大量实际网站兼容性测试 |
| Safari Credential Provider | 尚未实现及交付；需要完整 Xcode、扩展签名和系统集成验证 |
| Developer ID 公证 | 没有开发者证书与公证凭据，当前为本机临时签名版本 |
| macOS 14 实机 | 设置了最低版本，实际测试机为较新系统，不宣称最低版本已实机验证 |
| 独立安全审计 | 尚未进行 |

## 重现

```bash
./scripts/build.sh release
ACCOUNT_PLAYWRIGHT=/absolute/path/to/playwright node scripts/test-browser.cjs
```

应用内测试必须用独立演示目录：

```bash
"dist/Account Native.app/Contents/MacOS/AccountNative" \
  --demo --data-dir /tmp/an-test --ui-self-test
```

原生拒绝路径需先锁定该演示应用：

```bash
python3 scripts/test-native-bridge.py --app "$PWD/dist/Account Native.app" --data-dir /tmp/an-test
```

外部确认测试需启动带 `--bridge-ready` 的演示实例，并由用户在 macOS 中授权测试终端的辅助功能／自动化权限。`scripts/test-native-confirm.py` 只允许指定 `/tmp/an-*` 演示目录；不用于真实密码库。

## 联调准备更新

新增“连接与权限”页面，可在应用内检查辅助功能、注册 Chrome／Edge 通信清单并显示扩展目录。开发模式扩展公钥已固定，对应 ID `bdoabnohbdhcllgifbmjehgcjocfbhoi`，避免因移动目录导致 ID 改变。

本机只读 LocalAuthentication 检测返回 Touch ID 可用。设备支持不代表 Keychain 签名及实际指纹验证已通过；新版修正为显式使用 macOS Data Protection Keychain，启用时会立即验证一次，并显示系统错误码。

已安装 `.app` 的实际合成 Keychain 项探测返回 `-34018`（缺少 entitlement），测试项未成功写入。Touch ID 硬件可用，但临时签名版本尚不能使用 Data Protection Keychain，需配置有效应用签名与权限后继续。Account Native 的辅助功能检测为未授权。Chrome 通信已为固定扩展 ID 预备；浏览器加载及确认由用户配合完成。
