# 构建与发布

`./scripts/build.sh release` 生成本机临时签名应用与 ZIP，并运行全部核心测试。脚本只复制可执行文件、应用图标与第三方许可证；不复制用户数据、源码、日志或开发运行时。

当前开发机：Apple Silicon、Swift 6.4 Command Line Tools，使用安装的 macOS 26.5 SDK。包的最低系统版本为 macOS 14，但没有在 macOS 14 实机上验证。CLT 27 预览 SDK 缺少 SwiftUI 宏插件，构建脚本在此环境选择 26.5。

## Developer ID 分发

需要你自己的 Apple Developer 账户、Developer ID Application 证书、完整 Xcode 和公证凭据。工具不会索取或上传私钥。

1. 以 Release 构建并运行所有测试。
2. 使用自己的 Developer ID 分别签名内置 helper 和主应用，开启 hardened runtime；重新检查 Keychain 行为。
3. 使用 `codesign --verify --deep --strict` 验证签名。
4. 创建 ZIP，使用 `xcrun notarytool submit ... --wait` 提交公证。
5. 成功后 `xcrun stapler staple`，再重新生成分发 ZIP，记录 SHA-256。
6. 在全新用户环境、目标最低系统及至少一个现行系统上验证安装、解锁、备份恢复、扩展和权限引导。

本仓库不包含开发者证书，也不自动操作任何 Apple 账户。临时签名不能替代公证。

## Safari

当前版本没有包含 Safari Credential Provider Extension。此功能需要独立 extension target、AuthenticationServices 入口、Credential Provider entitlement、主应用与扩展的安全数据共享和受支持的签名配置。此环境只有 Command Line Tools，未完成系统集成验证；不能把添加一个未验证的 appex 当作已支持 Safari。

## 浏览器安装

先固定应用路径，再注册 Native Messaging 清单。扩展目前通过开发者模式安装，不在应用商店发布。安装脚本只接受 32 位 a–p 扩展 ID，没有通配 allowed_origins。

卸载原生通信清单：

```bash
python3 scripts/install-browser.py --app "/Applications/Account Native.app" --extension-id "实际ID" --browser chrome --uninstall
```

然后在浏览器中移除扩展。删除 `.app` 不删除 `Application Support/AccountNative` 下的密码库；请自行确认备份后管理数据。
