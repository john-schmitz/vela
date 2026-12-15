#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

if pgrep -x Vela >/dev/null 2>&1; then
  echo "error: Vela is already running. Quit it before running the UI smoke check." >&2
  exit 1
fi

SWIFT="${VELA_SWIFT:-}"
if [ -z "$SWIFT" ]; then
  if [ -x "$HOME/.local/share/vela-toolchain/usr/bin/swift" ]; then
    SWIFT="$HOME/.local/share/vela-toolchain/usr/bin/swift"
  else
    SWIFT="$(command -v swift)"
  fi
fi
SWIFTC="$(dirname "$SWIFT")/swiftc"
SDK="$(xcrun --show-sdk-path)"
OUT="dist/verify"
APP="dist/Vela.app"

rm -rf "$OUT"
mkdir -p "$OUT"
"$SWIFTC" -sdk "$SDK" Scripts/window-probe.swift -o "$OUT/window-probe"

make app >"$OUT/build.log"
codesign --verify --strict "$APP"
plutil -lint "$APP/Contents/Info.plist" >/dev/null

cleanup() {
  pkill -x Vela >/dev/null 2>&1 || true
}
trap cleanup EXIT

open -n "$APP" --args --ui-test
for _ in $(seq 1 30); do
  pgrep -x Vela >/dev/null 2>&1 && break
  sleep 0.1
done
if ! pgrep -x Vela >/dev/null 2>&1; then
  echo "FAIL: Vela did not start" >&2
  exit 1
fi
echo "PASS: preview instance launched"

sleep 0.5
open "vela://launcher?query=left"
panel=""
for _ in $(seq 1 30); do
  panel="$("$OUT/window-probe" Vela | grep 'layer=3 ' || true)"
  [ -n "$panel" ] && break
  sleep 0.1
done
if ! printf '%s' "$panel" | grep -q 'bounds=[0-9.-]*,[0-9.-]*,680,420'; then
  echo "FAIL: launcher panel not found at 680x420 (got: ${panel:-none})" >&2
  exit 1
fi
echo "PASS: launcher panel present ($panel)"
screencapture -x "$OUT/search.png"
echo "PASS: captured $OUT/search.png"

open -g "vela://bogus"
hud=""
for _ in $(seq 1 30); do
  hud="$("$OUT/window-probe" Vela | grep 'layer=25 .*bounds=[0-9.-]*,[0-9.-]*,500,132' || true)"
  [ -n "$hud" ] && break
  sleep 0.1
done
if [ -z "$hud" ]; then
  echo "FAIL: error HUD did not appear" >&2
  exit 1
fi
echo "PASS: error HUD present ($hud)"
screencapture -x "$OUT/hud.png"
echo "PASS: captured $OUT/hud.png"

hudGone=0
for _ in $(seq 1 50); do
  if ! "$OUT/window-probe" Vela | grep -q 'layer=25 .*bounds=[0-9.-]*,[0-9.-]*,500,132'; then
    hudGone=1
    break
  fi
  sleep 0.1
done
if [ "$hudGone" -ne 1 ]; then
  echo "FAIL: error HUD did not dismiss within 5s" >&2
  exit 1
fi
echo "PASS: error HUD dismissed"

echo "UI smoke checks passed. Real window movement still needs Accessibility permission."
