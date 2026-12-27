#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODE="${1:-release}"
SDK="${ACCOUNT_SDK:-$(xcrun --show-sdk-path)}"
# CLT 27 preview lacks SwiftUIMacros; use installed stable SDK when available.
if [[ -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk ]]; then SDK="${ACCOUNT_SDK:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"; fi
export CLANG_MODULE_CACHE_PATH="${TMPDIR:-/tmp}/account-clang-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="${TMPDIR:-/tmp}/account-swift-cache"
SCRATCH="$ROOT/.build/$MODE"
swift build --package-path "$ROOT" --scratch-path "$SCRATCH" --cache-path "${TMPDIR:-/tmp}/account-spm-cache" --disable-sandbox --sdk "$SDK" -c "$MODE"
BIN="$(swift build --package-path "$ROOT" --scratch-path "$SCRATCH" --disable-sandbox --sdk "$SDK" -c "$MODE" --show-bin-path)"
"$BIN/VaultSelfTest"
APP="$ROOT/dist/Account Native.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/AccountNative" "$BIN/AccountBridge" "$APP/Contents/MacOS/"
cp "$ROOT/docs/ARGON2-LICENSE" "$APP/Contents/Resources/"
if [[ ! -f "$ROOT/docs/AccountNative.icns" ]]; then
    swift -sdk "$SDK" "$ROOT/scripts/icon.swift" "$ROOT/docs/icon.png"
    mkdir -p "$ROOT/.build/AppIcon.iconset"
    for size in 16 32 128 256 512; do
        sips -z "$size" "$size" "$ROOT/docs/icon.png" --out "$ROOT/.build/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
        double=$((size * 2))
        sips -z "$double" "$double" "$ROOT/docs/icon.png" --out "$ROOT/.build/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns "$ROOT/.build/AppIcon.iconset" -o "$ROOT/docs/AccountNative.icns"
fi
cp "$ROOT/docs/AccountNative.icns" "$APP/Contents/Resources/"
mkdir -p "$APP/Contents/Resources/BrowserExtension"
cp "$ROOT/browser-extension/"* "$APP/Contents/Resources/BrowserExtension/"
python3 - "$APP" <<'PY'
import plistlib,sys,pathlib
app=pathlib.Path(sys.argv[1]); info={'CFBundleName':'Account Native','CFBundleDisplayName':'Account Native','CFBundleIdentifier':'com.nerkeler.account-native','CFBundleExecutable':'AccountNative','CFBundleIconFile':'AccountNative.icns','CFBundlePackageType':'APPL','CFBundleShortVersionString':'1.0.0','CFBundleVersion':'1','LSMinimumSystemVersion':'14.0','NSHighResolutionCapable':True,'NSPrincipalClass':'NSApplication','NSHumanReadableCopyright':'Account Native contributors','NSLocalNetworkUsageDescription':'仅在用户主动配置 WebDAV 备份时访问目标服务器。'}
with (app/'Contents/Info.plist').open('wb') as f: plistlib.dump(info,f)
PY
codesign --force --sign - --identifier com.nerkeler.account-native.bridge "$APP/Contents/MacOS/AccountBridge"
codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"
python3 - "$APP" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1]); files=list(p.rglob('*')); size=sum(f.stat().st_size for f in files if f.is_file())
assert size<30*1024*1024, 'Application exceeds 30 MiB budget'
assert not any(f.suffix.lower() in ('.db','.accountvault','.accountbackup','.log','.lock') or f.name.lower()=='aeskey' or f.name.startswith('.accountvault') for f in files), 'Private data in bundle'
print(f'BUNDLE PASS: {size/1024/1024:.2f} MiB; no vaults, keys, or logs bundled.')
PY
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ROOT/dist/Account-Native-arm64.zip"
ditto -c -k --keepParent "$ROOT/browser-extension" "$ROOT/dist/Account-Native-browser-extension.zip"
( cd "$ROOT/dist" && shasum -a 256 "Account-Native-arm64.zip" "Account-Native-browser-extension.zip" > SHA256SUMS.txt )
printf 'Built: %s\n' "$APP"
