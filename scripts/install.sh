#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"
USER_APPS="$HOME/Applications"
APP_DEST="$USER_APPS/PrismPet.app"
LEGACY_LAUNCHER="$USER_APPS/Antigravity PrismPet.app"
PLUGIN_DIR="$HOME/.gemini/config/plugins/prism-pet"
LAUNCH_AGENTS="$HOME/Library/LaunchAgents"
PLIST="$LAUNCH_AGENTS/io.local.prismpet.plist"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

# Always rebuild from current source so `git pull && bash scripts/install.sh` never installs stale dist/ artifacts
if [[ "${1:-}" != "--no-build" ]]; then
  bash "$ROOT/scripts/build.sh"
elif [[ ! -x "$DIST/PrismPet.app/Contents/MacOS/PrismPet" || ! -x "$DIST/bin/prism-pet-notify" || ! -f "$DIST/PrismPet.app/Contents/Resources/AppIcon.icns" ]]; then
  bash "$ROOT/scripts/build.sh"
fi

echo "[1/4] Stopping any running PrismPet instance..."
GUI_DOMAIN="gui/$(id -u)"
launchctl bootout "$GUI_DOMAIN/io.local.prismpet" 2>/dev/null || launchctl bootout "$GUI_DOMAIN" "$PLIST" 2>/dev/null || launchctl unload "$PLIST" 2>/dev/null || true
pkill -x PrismPet 2>/dev/null || true
sleep 0.2

echo "[2/4] Installing unified PrismPet.app to $APP_DEST..."
mkdir -p "$USER_APPS"
# Remove legacy duplicate launcher so Launchpad displays ONLY ONE crisp PrismPet app
if [[ -d "$LEGACY_LAUNCHER" ]]; then
  [[ -x "$LSREGISTER" ]] && "$LSREGISTER" -u "$LEGACY_LAUNCHER" >/dev/null 2>&1 || true
  rm -rf "$LEGACY_LAUNCHER"
fi
rm -rf "$APP_DEST"
cp -R "$DIST/PrismPet.app" "$APP_DEST"
xattr -cr "$APP_DEST" 2>/dev/null || true
if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP_DEST" >/dev/null 2>&1 || true
fi
touch "$APP_DEST"
[[ -x "$LSREGISTER" ]] && "$LSREGISTER" -f "$APP_DEST" >/dev/null 2>&1 || true

echo "[3/4] Installing Antigravity native hook plugin to $PLUGIN_DIR..."
mkdir -p "$PLUGIN_DIR/bin" "$PLUGIN_DIR/theme"
cp "$ROOT/plugin/plugin.json" "$PLUGIN_DIR/plugin.json"
cp "$ROOT/plugin/hooks.json" "$PLUGIN_DIR/hooks.json"
cp "$DIST/bin/prism-pet-notify" "$PLUGIN_DIR/bin/prism-pet-notify"
chmod 755 "$PLUGIN_DIR/bin/prism-pet-notify"
cp "$ROOT/theme/prism-lite.css" "$PLUGIN_DIR/theme/prism-lite.css"
cp "$DIST/prism-frontend.js" "$PLUGIN_DIR/prism-frontend.js"
xattr -cr "$PLUGIN_DIR" 2>/dev/null || true

echo "[4/4] Registering LaunchAgent for silent auto-start & launching PrismPet..."
mkdir -p "$LAUNCH_AGENTS"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>io.local.prismpet</string>
  <key>ProgramArguments</key>
  <array>
    <string>$APP_DEST/Contents/MacOS/PrismPet</string>
    <string>--background</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <false/>
  <key>AbandonProcessGroup</key>
  <true/>
</dict>
</plist>
EOF
plutil -lint "$PLIST" >/dev/null 2>&1 || true

launchctl bootstrap "$GUI_DOMAIN" "$PLIST" 2>/dev/null || launchctl load "$PLIST" 2>/dev/null || open -a "$APP_DEST" --args --background

echo ""
echo "✅ PrismPet v7.11.0 安装完成并已在后台静默启动！"
echo "   • 右上角菜单栏：可随时切换 20 只灵宠、3 档画质、5 套主题与手账统计"
echo "   • 启动台 / Spotlight 点击「PrismPet」：一键启动或激活 Antigravity 框内多宠钢琴舞台"
