#!/usr/bin/env python3
"""Register only the extension IDs supplied by the user. No browser database access."""
import argparse,json,pathlib,re,os
p=argparse.ArgumentParser();p.add_argument('--app',required=True,type=pathlib.Path);p.add_argument('--extension-id',required=True);p.add_argument('--browser',choices=['chrome','edge'],default='chrome');p.add_argument('--uninstall',action='store_true');a=p.parse_args()
if not re.fullmatch('[a-p]{32}',a.extension_id):p.error('扩展 ID 必须是 32 个 a-p 字符')
folder={'chrome':'Google/Chrome','edge':'Microsoft Edge'}[a.browser]
target=pathlib.Path.home()/'Library/Application Support'/folder/'NativeMessagingHosts/com.nerkeler.account_native.json'
if a.uninstall:
 target.unlink(missing_ok=True);print('已移除原生通信清单');raise SystemExit
host=a.app.resolve()/'Contents/MacOS/AccountBridge'
if not host.is_file():p.error('未找到应用内的 AccountBridge；请先构建')
import plistlib,subprocess
try:bundle_id=plistlib.loads((a.app.resolve()/'Contents/Info.plist').read_bytes())['CFBundleIdentifier']
except Exception:bundle_id=None
if bundle_id!='com.nerkeler.account-native':p.error('Bundle ID 不是 com.nerkeler.account-native，拒绝注册非官方应用')
if subprocess.run(['codesign','--verify','--strict',str(a.app.resolve())],capture_output=True).returncode!=0:p.error('应用代码签名校验失败；请使用本机构建的 Account Native.app')
obj={'name':'com.nerkeler.account_native','description':'Account Native local credential bridge','path':str(host),'type':'stdio','allowed_origins':['chrome-extension://'+a.extension_id+'/']}
target.parent.mkdir(parents=True,exist_ok=True);target.write_text(json.dumps(obj,indent=2));target.chmod(0o600);print('已安装：',target)
