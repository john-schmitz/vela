#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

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
PREVIEW="dist/VelaPreview.app"
PREVIEW_BUNDLE_ID="dev.john.vela.preview"
PREVIEW_OWNER="VelaPreview"
PREVIEW_EXEC_PATTERN='dist/VelaPreview.app/Contents/MacOS/Vela'
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

probe() {
  "$OUT/window-probe" "$PREVIEW_OWNER"
}

stop_preview() {
  pkill -f "$PREVIEW_EXEC_PATTERN" >/dev/null 2>&1 || true
  for _ in $(seq 1 30); do
    pgrep -f "$PREVIEW_EXEC_PATTERN" >/dev/null 2>&1 || return 0
    sleep 0.1
  done
}

cleanup() {
  stop_preview
  # Leaving the preview registered would make it compete with the installed app for vela:// links.
  "$LSREGISTER" -u "$PWD/$PREVIEW" >/dev/null 2>&1 || true
}
trap cleanup EXIT

launch_preview() {
  stop_preview
  open -n "$PWD/$PREVIEW" --args --ui-test --config "$PWD/$OUT/preview-config.json" "$@"
  for _ in $(seq 1 40); do
    pgrep -f "$PREVIEW_EXEC_PATTERN" >/dev/null 2>&1 && return 0
    sleep 0.1
  done
  return 1
}

wait_for_panel() {
  local panel=""
  for _ in $(seq 1 40); do
    panel="$(probe | grep 'layer=3 ' || true)"
    if printf '%s' "$panel" | grep -q 'bounds=[0-9.-]*,[0-9.-]*,680,420'; then
      printf '%s\n' "$panel"
      return 0
    fi
    sleep 0.1
  done
  return 1
}

capture_query() {
  local name="$1"
  local query="$2"
  local delay="$3"
  if ! launch_preview; then
    echo "FAIL: VelaPreview did not start" >&2
    exit 1
  fi
  sleep 0.4
  open -a "$PWD/$PREVIEW" "vela://launcher?query=$query"
  local panel=""
  if ! panel="$(wait_for_panel)"; then
    echo "FAIL: launcher panel not found at 680x420 for query '$query' (got: ${panel:-none})" >&2
    exit 1
  fi
  sleep "$delay"
  screencapture -x "$OUT/$name.png"
  echo "PASS: launcher panel present for '$query' ($panel)"
  echo "PASS: captured $OUT/$name.png"
}

capture_file_search() {
  local name="$1"
  local query="$2"
  local delay="$3"
  if ! launch_preview --ui-test-file "$query"; then
    echo "FAIL: VelaPreview did not start" >&2
    exit 1
  fi
  local panel=""
  if ! panel="$(wait_for_panel)"; then
    echo "FAIL: file search panel not found at 680x420 for '$query' (got: ${panel:-none})" >&2
    exit 1
  fi
  sleep "$delay"
  screencapture -x "$OUT/$name.png"
  echo "PASS: file search panel present for '$query' ($panel)"
  echo "PASS: captured $OUT/$name.png"
}

stop_preview
rm -rf "$OUT" "$PREVIEW"
mkdir -p "$OUT"
"$SWIFTC" -sdk "$SDK" Scripts/window-probe.swift -o "$OUT/window-probe"

make app >"$OUT/build.log"
codesign --verify --strict "$APP"
plutil -lint "$APP/Contents/Info.plist" >/dev/null

ditto "$APP" "$PREVIEW"
PLIST="$PREVIEW/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string "$PREVIEW_BUNDLE_ID" "$PLIST"
plutil -replace CFBundleName -string "$PREVIEW_OWNER" "$PLIST"
plutil -replace CFBundleDisplayName -string "$PREVIEW_OWNER" "$PLIST"
plutil -lint "$PLIST" >/dev/null
codesign --force --sign - --identifier "$PREVIEW_BUNDLE_ID" \
  --requirements '=designated => identifier "dev.john.vela.preview"' \
  --timestamp=none "$PREVIEW"
codesign --verify --strict "$PREVIEW"
echo "PASS: signed preview bundle ($PREVIEW_BUNDLE_ID)"

capture_query "search" "left" 0.5
capture_query "app" "safari" 0.5
capture_query "calculator" "2%2B2" 0.5
capture_query "file-option" "report" 1.0
capture_query "web" "zzzz" 0.7
capture_query "setting" "wifi" 0.8
capture_query "finder" "finder" 0.8
capture_query "shutdown" "shutdown" 0.8
capture_query "lock" "lock" 0.8
capture_file_search "file" "report" 1.5

open -g -a "$PWD/$PREVIEW" "vela://bogus"
hud=""
for _ in $(seq 1 40); do
  hud="$(probe | grep 'layer=25 .*bounds=[0-9.-]*,[0-9.-]*,500,132' || true)"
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
  if ! probe | grep -q 'layer=25 .*bounds=[0-9.-]*,[0-9.-]*,500,132'; then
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
