#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "[1/3] Building PrismPet..."
bash "$ROOT/scripts/build.sh"

if command -v node >/dev/null 2>&1; then
  echo "[2/3] Running web runtime module tests..."
  node "$ROOT/tools/verify_web_modules.mjs"
else
  echo "[2/3] Skipping web module unit tests (node not installed)."
fi

echo "[3/3] Running native Swift verification suite..."
TMP_BIN="$(mktemp "${TMPDIR:-/tmp}/prismpet_verify.XXXXXX")"
trap 'rm -f "$TMP_BIN"' EXIT
find "$ROOT/app" -name "*.swift" ! -name "main.swift" -print0 \
  | sort -z \
  | xargs -0 swiftc -parse-as-library -framework AVFoundation -framework AudioToolbox "$ROOT/tools/verify_v5.swift" -o "$TMP_BIN"
"$TMP_BIN"
