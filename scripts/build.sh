#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Mac NTFS.app"
APP_DIR="$ROOT_DIR/outputs/$APP_NAME"
EXECUTABLE="$APP_DIR/Contents/MacOS/MacNTFSAssistant"
RESOURCE_DIR="$APP_DIR/Contents/Resources"
MODULE_CACHE="$ROOT_DIR/.build/module-cache"
SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"
TARGET="arm64-apple-macosx13.0"
CONFIGURATION="${CONFIGURATION:-release}"

case "$CONFIGURATION" in
  debug) OPTIMIZATION_FLAGS=(-Onone -g) ;;
  release) OPTIMIZATION_FLAGS=(-O) ;;
  *) echo "未知构建配置: $CONFIGURATION（可选 debug 或 release）" >&2; exit 1 ;;
esac

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$RESOURCE_DIR" "$MODULE_CACHE"

echo "→ 构建配置: $CONFIGURATION"
echo "→ 目标架构: $TARGET"

swiftc \
  -swift-version 6 \
  -parse-as-library \
  -strict-concurrency=complete \
  -warn-concurrency \
  -target "$TARGET" \
  -sdk "$SDK_PATH" \
  -module-cache-path "$MODULE_CACHE" \
  "${OPTIMIZATION_FLAGS[@]}" \
  "$ROOT_DIR"/Sources/MacNTFSAssistant/*.swift \
  -framework SwiftUI \
  -framework AppKit \
  -framework DiskArbitration \
  -framework ServiceManagement \
  -o "$EXECUTABLE"

cp "$ROOT_DIR/Sources/MacNTFSAssistant/Info.plist" "$APP_DIR/Contents/Info.plist"
plutil -lint "$APP_DIR/Contents/Info.plist" >/dev/null

if [ -f "$ROOT_DIR/MacNTFS.icns" ]; then
  cp "$ROOT_DIR/MacNTFS.icns" "$RESOURCE_DIR/MacNTFS.icns"
fi

if [ -d "$ROOT_DIR/Resources" ]; then
  cp -R "$ROOT_DIR/Resources/." "$RESOURCE_DIR/"
fi

touch "$APP_DIR"

if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP_DIR"
  codesign --verify --deep --strict "$APP_DIR"
fi

echo "✓ 构建完成: $APP_DIR"
echo "→ 可执行架构: $(lipo -archs "$EXECUTABLE")"
