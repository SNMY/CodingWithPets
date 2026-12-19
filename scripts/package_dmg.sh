#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"

echo "=== Building Universal (Apple Silicon arm64 + Intel x86_64) PrismPet.app ==="
bash "$ROOT/scripts/build.sh" --universal

APP="$DIST/PrismPet.app"
VER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
DMG_NAME="PrismPet-v${VER}-Universal.dmg"
DMG_PATH="$DIST/$DMG_NAME"
STAGE="$DIST/dmg_stage"

echo "=== Verifying Universal architectures & strict bundle signature ==="
APP_ARCHS="$(lipo -archs "$APP/Contents/MacOS/PrismPet")"
HOOK_ARCHS="$(lipo -archs "$APP/Contents/Resources/plugin/bin/prism-pet-notify")"
echo "  PrismPet.app archs:     $APP_ARCHS"
echo "  prism-pet-notify archs: $HOOK_ARCHS"
codesign --verify --deep --strict "$APP"

rm -rf "$STAGE" "$DMG_PATH"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/PrismPet.app"
ln -s /Applications "$STAGE/Applications"

echo "=== Packaging compressed drag-to-Applications DMG ==="
hdiutil create \
  -volname "PrismPet" \
  -srcfolder "$STAGE" \
  -ov \
  -format UDZO \
  "$DMG_PATH" >/dev/null

rm -rf "$STAGE"

echo ""
echo "✅ 通用拖拽安装包已生成：$DMG_PATH"
ls -lh "$DMG_PATH"
shasum -a 256 "$DMG_PATH"
