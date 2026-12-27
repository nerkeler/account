# Account Native

此目录是独立 macOS 实现，避免将改动混入旧 account.py / account-mac 代码。

核心测试、浏览器页面测试、Native Messaging 拒绝路径和授权后的端到端填充分开记录。构建或单元测试通过不能替代 Chrome 扩展加载、辅助功能授权、Touch ID 和真实 WebDAV 验证。

恢复联调前核对原任务尚未完成的验收、应用签名/权限状态、Native Messaging manifest 的路径和已加载扩展；浏览器加载完成不代表主机进程已经握手成功。只读取所需配置，不读取实际密码库。

使用 scripts/ 中现有测试入口，并先核对其隔离条件。测试使用 --demo 和独立 data-dir；真实密码、主密码、WebDAV 凭据由用户在应用中输入。发生权限阻断时继续可运行的隔离测试，并精确记录待人工完成的步骤。
