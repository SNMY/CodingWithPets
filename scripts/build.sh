#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"
APP="$DIST/PrismPet.app"
UNIVERSAL=0
if [[ "${1:-}" == "--universal" ]]; then
  UNIVERSAL=1
fi

if ! command -v swiftc >/dev/null 2>&1 || ! command -v clang >/dev/null 2>&1; then
  echo "❌ 未检测到 macOS 命令行编译工具 (swiftc / clang)。" >&2
  echo "👉 请先在终端执行一次：xcode-select --install" >&2
  exit 1
fi

# Auto-detect GitHub repository URL from env or git origin remote
UPDATE_REPO_URL="${PRISMPET_REPO_URL:-}"
GITHUB_REPO="${PRISMPET_GITHUB_REPO:-}"
if command -v git >/dev/null 2>&1; then
  ORIGIN_URL="$(git -C "$ROOT" config --get remote.origin.url 2>/dev/null || true)"
  if [[ -z "$UPDATE_REPO_URL" && -n "$ORIGIN_URL" ]]; then
    UPDATE_REPO_URL="$(echo "$ORIGIN_URL" | sed -E 's#^ssh://git@([^:/]+)(:[0-9]+)?/(.+)$#https://\1/\3#; s#^git@([^:]+):(.+)$#https://\1/\2#; s#\.git$##')"
  fi
  if [[ -z "$GITHUB_REPO" && "$ORIGIN_URL" == *"github.com"* ]]; then
    GITHUB_REPO="$(echo "$ORIGIN_URL" | sed -E 's#^.*github\.com[:/]([^/]+/[^/.]+)(\.git)?$#\1#')"
  fi
fi
UPDATE_REPO_URL="${UPDATE_REPO_URL:-https://github.com/SNMY/CodingWithPets}"
GITHUB_REPO="${GITHUB_REPO:-SNMY/CodingWithPets}"

rm -rf "$DIST"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/plugin/bin" "$DIST/bin"

echo "[1/4] Assembling modular web frontend (prism-frontend.js)..."
cat \
  "$ROOT/web/modules/01-runtime.js" \
  "$ROOT/web/modules/02-static-theme.js" \
  "$ROOT/web/modules/03-footer-hud.js" \
  "$ROOT/web/modules/04-playhead-pet.js" \
  "$ROOT/web/modules/05-interaction.js" \
  "$ROOT/web/modules/06-music-visualizer.js" \
  "$ROOT/web/modules/07-settings-popover.js" \
  "$ROOT/web/modules/08-perimeter-ring.js" \
  > "$DIST/prism-frontend.js"

if command -v node >/dev/null 2>&1; then
  node --check "$DIST/prism-frontend.js"
fi

echo "[2/4] Compiling ultra-fast C hook notifier (prism-pet-notify)..."
if [[ "$UNIVERSAL" -eq 1 ]]; then
  clang -O2 -Wall -Wextra -mmacosx-version-min=13.0 -arch arm64 -arch x86_64 \
    "$ROOT/hooks/prism-pet-notify.c" -o "$DIST/bin/prism-pet-notify"
else
  clang -O2 -Wall -Wextra -mmacosx-version-min=13.0 \
    "$ROOT/hooks/prism-pet-notify.c" -o "$DIST/bin/prism-pet-notify"
fi
chmod 755 "$DIST/bin/prism-pet-notify"

SWIFT_SOURCES=(
  "$ROOT/app/Core/ConfigStore.swift"
  "$ROOT/app/Core/EventBus.swift"
  "$ROOT/app/Core/AppLifecycleManager.swift"
  "$ROOT/app/Audio/NativePianoSampler.swift"
  "$ROOT/app/Telemetry/TranscriptMetrics.swift"
  "$ROOT/app/Telemetry/OfficialQuotaService.swift"
  "$ROOT/app/Telemetry/StatsStore.swift"
  "$ROOT/app/Sprites/SpriteProvider.swift"
  "$ROOT/app/Sprites/Pixel16Renderer.swift"
  "$ROOT/app/Sprites/Pixel32Renderer.swift"
  "$ROOT/app/Sprites/HDSpriteLoader.swift"
  "$ROOT/app/Sprites/CustomPetImporter.swift"
  "$ROOT/app/Sprites/AppIconManager.swift"
  "$ROOT/app/Bridge/HookUDPServer.swift"
  "$ROOT/app/Bridge/WindowTracker.swift"
  "$ROOT/app/Bridge/CDPClient.swift"
  "$ROOT/app/DesktopPet/DesktopPetWindow.swift"
  "$ROOT/app/UI/MenuBarController.swift"
  "$ROOT/app/main.swift"
)

SWIFT_FRAMEWORKS=(
  -framework AppKit
  -framework AudioToolbox
  -framework AVFoundation
  -framework Foundation
  -framework CoreGraphics
  -framework ImageIO
  -framework IOKit
  -framework QuartzCore
)

if [[ "$UNIVERSAL" -eq 1 ]]; then
  echo "[3/4] Compiling Universal (arm64 + x86_64) Swift macOS app (PrismPet.app)..."
  swiftc -O -target arm64-apple-macos13.0 "${SWIFT_FRAMEWORKS[@]}" "${SWIFT_SOURCES[@]}" -o "$DIST/bin/PrismPet-arm64"
  swiftc -O -target x86_64-apple-macos13.0 "${SWIFT_FRAMEWORKS[@]}" "${SWIFT_SOURCES[@]}" -o "$DIST/bin/PrismPet-x86_64"
  lipo -create "$DIST/bin/PrismPet-arm64" "$DIST/bin/PrismPet-x86_64" -output "$APP/Contents/MacOS/PrismPet"
  rm -f "$DIST/bin/PrismPet-arm64" "$DIST/bin/PrismPet-x86_64"
else
  echo "[3/4] Compiling modular Swift macOS app (PrismPet.app)..."
  swiftc -O "${SWIFT_FRAMEWORKS[@]}" "${SWIFT_SOURCES[@]}" -o "$APP/Contents/MacOS/PrismPet"
fi

chmod 755 "$APP/Contents/MacOS/PrismPet"
cp "$DIST/prism-frontend.js" "$APP/Contents/Resources/prism-frontend.js"
cp "$ROOT/theme/prism-lite.css" "$APP/Contents/Resources/prism-lite.css"

# Embed Antigravity hook plugin directly inside PrismPet.app so dragging from .dmg requires 0 CLI scripts!
cp "$ROOT/plugin/plugin.json" "$APP/Contents/Resources/plugin/plugin.json"
cp "$ROOT/plugin/hooks.json" "$APP/Contents/Resources/plugin/hooks.json"
cp "$DIST/bin/prism-pet-notify" "$APP/Contents/Resources/plugin/bin/prism-pet-notify"
chmod 755 "$APP/Contents/Resources/plugin/bin/prism-pet-notify"

if [[ ! -f "$ROOT/assets/AppIcon.icns" && -f "$ROOT/tools/generate_app_icon.swift" ]]; then
  swiftc -parse-as-library \
    "$ROOT/app/Core/ConfigStore.swift" \
    "$ROOT/app/Sprites/SpriteProvider.swift" \
    "$ROOT/app/Sprites/Pixel16Renderer.swift" \
    "$ROOT/app/Sprites/Pixel32Renderer.swift" \
    "$ROOT/app/Sprites/HDSpriteLoader.swift" \
    "$ROOT/app/Sprites/CustomPetImporter.swift" \
    "$ROOT/app/Sprites/AppIconManager.swift" \
    "$ROOT/tools/generate_app_icon.swift" \
    -o "$DIST/bin/generate_app_icon"
  "$DIST/bin/generate_app_icon"
  rm -f "$DIST/bin/generate_app_icon"
fi
if [[ -f "$ROOT/assets/AppIcon.icns" ]]; then
  cp "$ROOT/assets/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi
if [[ -d "$ROOT/assets/sprites" ]]; then
  cp -R "$ROOT/assets/sprites" "$APP/Contents/Resources/sprites"
fi
if [[ -d "$ROOT/assets/styles" ]]; then
  cp -R "$ROOT/assets/styles" "$APP/Contents/Resources/styles"
fi
if [[ -d "$ROOT/assets/props" ]]; then
  cp -R "$ROOT/assets/props" "$APP/Contents/Resources/props"
fi

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>zh_CN</string>
  <key>CFBundleDisplayName</key>
  <string>PrismPet</string>
  <key>CFBundleExecutable</key>
  <string>PrismPet</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIconName</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>io.local.prismpet</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>PrismPet</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>7.11.0</string>
  <key>CFBundleVersion</key>
  <string>96</string>
  <key>PPUpdateRepoURL</key>
  <string>$UPDATE_REPO_URL</string>
  <key>PPGitHubRepo</key>
  <string>$GITHUB_REPO</string>
  <key>LSApplicationCategoryType</key>
  <string>public.app-category.developer-tools</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSHumanReadableCopyright</key>
  <string>Copyright © 2026 PrismPet Contributors. MIT License.</string>
</dict>
</plist>
EOF

echo -n "APPL????" > "$APP/Contents/PkgInfo"

xattr -cr "$APP" "$DIST/bin/prism-pet-notify" 2>/dev/null || true
if command -v codesign >/dev/null 2>&1; then
  codesign --force --sign - "$APP/Contents/Resources/plugin/bin/prism-pet-notify" >/dev/null 2>&1
  codesign --force --deep --sign - "$APP" >/dev/null 2>&1
  codesign --force --sign - "$DIST/bin/prism-pet-notify" >/dev/null 2>&1
fi

echo "[4/4] Build complete:"
ls -lh "$APP/Contents/MacOS/PrismPet" "$DIST/bin/prism-pet-notify" "$DIST/prism-frontend.js"
