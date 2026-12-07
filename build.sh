#!/bin/bash
# Meowmo 构建脚本
#   ./build.sh            编译 → 安装到 ~/Applications → 启动
#   ./build.sh --no-install  只编译，产物在 build/Meowmo.app
#   ./build.sh --zip      编译并打包 build/Meowmo.zip（用于 GitHub Release）
set -euo pipefail
cd "$(dirname "$0")"

NAME="Meowmo"
APP="build/$NAME.app"
INSTALL=1
ZIP=0
for arg in "$@"; do
  case "$arg" in
    --no-install) INSTALL=0 ;;
    --zip) ZIP=1; INSTALL=0 ;;
    *) echo "未知参数：$arg"; exit 1 ;;
  esac
done

if ! command -v swiftc >/dev/null 2>&1; then
  echo "❌ 缺少 Swift 编译器。先运行：xcode-select --install"
  exit 1
fi

echo "🐱 编译 $NAME …"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

MIN_OS="13.0"
ARCH="$(uname -m)"
if [ "$ZIP" = 1 ]; then
  # 发布包：尽量同时支持 Apple 芯片和 Intel；Intel 编不过时退回只含 Apple 芯片
  swiftc -O -parse-as-library -target "arm64-apple-macos$MIN_OS" Sources/$NAME/*.swift -o "build/$NAME-arm64"
  if swiftc -O -parse-as-library -target "x86_64-apple-macos$MIN_OS" Sources/$NAME/*.swift -o "build/$NAME-x86_64"; then
    lipo -create "build/$NAME-arm64" "build/$NAME-x86_64" -output "$APP/Contents/MacOS/$NAME"
    echo "🧩 架构：Apple 芯片 + Intel"
  else
    echo "⚠️  Intel 版编译失败（本机工具链缺少 x86_64 库），发布包只包含 Apple 芯片版"
    cp "build/$NAME-arm64" "$APP/Contents/MacOS/$NAME"
  fi
  rm -f "build/$NAME-arm64" "build/$NAME-x86_64"
else
  swiftc -O -parse-as-library -target "$ARCH-apple-macos$MIN_OS" Sources/$NAME/*.swift -o "$APP/Contents/MacOS/$NAME"
fi

cp Resources/Info.plist "$APP/Contents/Info.plist"

# 应用图标：PNG → icns
ICONSET="build/AppIcon.iconset"
rm -rf "$ICONSET"; mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2))
  sips -z $d $d Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET"

codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "✅ 构建完成：$APP"

if [ "$ZIP" = 1 ]; then
  rm -f "build/$NAME.zip"
  ditto -c -k --keepParent "$APP" "build/$NAME.zip"
  echo "📦 发布包：build/$NAME.zip"
fi

if [ "$INSTALL" = 1 ]; then
  pkill -x "$NAME" 2>/dev/null || true
  mkdir -p "$HOME/Applications"
  rm -rf "$HOME/Applications/$NAME.app"
  cp -R "$APP" "$HOME/Applications/"
  open "$HOME/Applications/$NAME.app"
  echo "🐾 已安装并启动：~/Applications/$NAME.app —— 看看菜单栏右上角的小猫"
fi
