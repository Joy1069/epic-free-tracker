#!/usr/bin/env bash
# 一键补齐 android/ 与 ios/ 平台工程（不改动 lib/ 里已写好的代码）
#
# 用法：在项目根目录（有 pubspec.yaml 的这一层）执行
#   bash tool/setup.sh
#
# 可选：自定义包名 / Bundle ID 前缀，默认 com.example
#   ORG=com.yourcompany bash tool/setup.sh

set -euo pipefail

ORG="${ORG:-com.example}"
NAME="epic_free"
APP_LABEL="Epic 喜加一"
TMP="_platform_tmp"

if ! command -v flutter >/dev/null 2>&1; then
  echo "❌ 没找到 flutter 命令。请先安装 Flutter SDK（3.22 及以上）：https://docs.flutter.dev/get-started/install"
  exit 1
fi

echo "==> 1/4 用 Flutter 生成一份干净的平台工程（进程隔离，避免覆盖 lib/）"
rm -rf "$TMP"
flutter create --platforms=android,ios --project-name "$NAME" --org "$ORG" "$TMP"

echo "==> 2/4 拷贝 android / ios 到当前项目"
cp -R "$TMP/android" ./android
cp -R "$TMP/ios" ./ios
rm -rf "$TMP"

echo "==> 3/4 设置应用显示名：$APP_LABEL"
# Android
if [ -f android/app/src/main/AndroidManifest.xml ]; then
  python3 - <<'PY'
import re, pathlib
p = pathlib.Path('android/app/src/main/AndroidManifest.xml')
s = p.read_text(encoding='utf-8')
s = re.sub(r'android:label="[^"]*"', 'android:label="Epic 喜加一"', s)
p.write_text(s, encoding='utf-8')
print('  android:label 已设置')
PY
fi
# iOS
if [ -f ios/Runner/Info.plist ]; then
  python3 - <<'PY'
import re, pathlib
p = pathlib.Path('ios/Runner/Info.plist')
s = p.read_text(encoding='utf-8')
for key in ('CFBundleDisplayName', 'CFBundleName'):
    s = re.sub(r'(<key>%s</key>\s*<string>)[^<]*(</string>)' % key, r'\g<1>Epic 喜加一\g<2>', s)
p.write_text(s, encoding='utf-8')
print('  Info.plist 显示名已设置')
PY
fi

echo "==> 3.5 补 Android 联网权限（release 包默认没有，不加会拿不到数据）"
python3 - <<'PY2'
import pathlib, re
p = pathlib.Path('android/app/src/main/AndroidManifest.xml')
s = p.read_text(encoding='utf-8')
if 'android.permission.INTERNET' not in s:
    s = re.sub(r'(<manifest[^>]*>)', r'\1\n    <uses-permission android:name="android.permission.INTERNET"/>', s, count=1)
    p.write_text(s, encoding='utf-8')
    print('  INTERNET 权限已添加')
else:
    print('  INTERNET 权限已存在')
PY2

echo "==> 4/4 拉依赖 + 生成图标"
flutter pub get
dart run flutter_launcher_icons

echo ""
echo "✅ 完成。接着执行："
echo "   Android 真机/调试：flutter run"
echo "   Android 安装包：  flutter build apk --release"
echo "   iOS（需 macOS）：  flutter build ipa --release"
