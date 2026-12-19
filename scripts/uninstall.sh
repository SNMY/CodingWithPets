#!/usr/bin/env bash
set -euo pipefail

USER_APPS="$HOME/Applications"
PLUGIN_DIR="$HOME/.gemini/config/plugins/prism-pet"
PLIST="$HOME/Library/LaunchAgents/io.local.prismpet.plist"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
PURGE="${1:-}"

echo "[1/3] Stopping PrismPet & unloading LaunchAgent..."
launchctl bootout "gui/$(id -u)" "$PLIST" 2>/dev/null || launchctl unload "$PLIST" 2>/dev/null || true
rm -f "$PLIST"
pkill -x PrismPet 2>/dev/null || true

echo "[2/3] Removing installed app & plugin..."
for app in "$USER_APPS/PrismPet.app" "$USER_APPS/Antigravity PrismPet.app"; do
  if [[ -d "$app" ]]; then
    [[ -x "$LSREGISTER" ]] && "$LSREGISTER" -u "$app" >/dev/null 2>&1 || true
    rm -rf "$app"
  fi
done
rm -rf "$PLUGIN_DIR"

if [[ "$PURGE" == "--purge" ]]; then
  rm -f "$HOME/.gemini/config/prism-pet.json" \
        "$HOME/.gemini/config/prism-pet-stats.json" \
        "$HOME/.gemini/config/prism-pet-quota-cache.json"
  echo "  (Purged ~/.gemini/config/prism-pet*.json user preferences, stats & quota cache)"
fi

echo "[3/3] Done! PrismPet has been cleanly uninstalled."
echo "(If Antigravity is currently open, reload or restart its window once to restore the default UI.)"
if [[ "$PURGE" != "--purge" ]]; then
  echo "(Your preferences at ~/.gemini/config/prism-pet.json were preserved; pass --purge to remove them too.)"
fi
