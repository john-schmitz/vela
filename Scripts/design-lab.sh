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
VARIANTS="${1:-design/design-variants.json}"
case "$VARIANTS" in
  /*) ;;
  *) VARIANTS="$PWD/$VARIANTS" ;;
esac
OUT="$PWD/dist/design"
WORK="$OUT/.work"
APP="$PWD/dist/VelaDesignLab.app"
LAB_BUNDLE_ID="dev.john.vela.designlab"
LAB_OWNER="VelaDesignLab"
LAB_EXEC_PATTERN='dist/VelaDesignLab.app/Contents/MacOS/VelaDesigner'
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

OPEN_PID=""

stop_lab() {
  pkill -f "$LAB_EXEC_PATTERN" >/dev/null 2>&1 || true
  for _ in $(seq 1 30); do
    pgrep -f "$LAB_EXEC_PATTERN" >/dev/null 2>&1 || return 0
    sleep 0.1
  done
}

cleanup() {
  stop_lab
  "$LSREGISTER" -u "$APP" >/dev/null 2>&1 || true
  if [ -n "$OPEN_PID" ]; then
    kill "$OPEN_PID" >/dev/null 2>&1 || true
    wait "$OPEN_PID" 2>/dev/null || true
  fi
}
trap cleanup EXIT

if [ ! -f "$VARIANTS" ]; then
  echo "FAIL: variant file not found: $VARIANTS" >&2
  exit 1
fi

stop_lab
rm -rf "$OUT" "$APP"
mkdir -p "$OUT" "$WORK"

if ! make designer-app VELA_SWIFT="$SWIFT" >"$OUT/build.log" 2>&1; then
  echo "FAIL: make designer-app failed" >&2
  cat "$OUT/build.log" >&2
  exit 1
fi
codesign --verify --strict "$PWD/dist/VelaDesigner.app"

"$SWIFTC" -sdk "$SDK" Scripts/window-probe.swift -o "$WORK/window-probe"

ditto "$PWD/dist/VelaDesigner.app" "$APP"
PLIST="$APP/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string "$LAB_BUNDLE_ID" "$PLIST"
plutil -replace CFBundleName -string "$LAB_OWNER" "$PLIST"
plutil -replace CFBundleDisplayName -string "$LAB_OWNER" "$PLIST"
plutil -lint "$PLIST" >/dev/null
codesign --force --sign - --identifier "$LAB_BUNDLE_ID" \
  --requirements '=designated => identifier "dev.john.vela.designlab"' \
  --timestamp=none "$APP"
codesign --verify --strict "$APP"
echo "PASS: signed design lab bundle ($LAB_BUNDLE_ID)"

open -n -W "$APP" --args --design-lab "$VARIANTS" --design-work "$WORK" --design-output "$OUT" &
OPEN_PID=$!

DEADLINE=$((SECONDS + 180))
while true; do
  if [ -f "$WORK/done" ]; then
    DONE="$(head -n 1 "$WORK/done" | tr -d '\r')"
    if [ "$DONE" = "ok" ]; then
      break
    fi
    echo "FAIL: design lab error: ${DONE#error: }" >&2
    if [ -f "$WORK/report.txt" ]; then
      sed 's/^/  /' "$WORK/report.txt" >&2 || true
    fi
    exit 1
  fi

  if [ -f "$WORK/ready" ]; then
    INDEX=""
    SLUG=""
    WINDOW=""
    WIDTH=""
    HEIGHT=""
    while IFS='=' read -r KEY VALUE; do
      case "$KEY" in
        index) INDEX="$VALUE" ;;
        slug) SLUG="$VALUE" ;;
        window) WINDOW="$VALUE" ;;
        width) WIDTH="$VALUE" ;;
        height) HEIGHT="$VALUE" ;;
      esac
    done < "$WORK/ready"
    if [ -z "$INDEX" ] || [ -z "$SLUG" ] || [ -z "$WINDOW" ] || [ -z "$WIDTH" ] || [ -z "$HEIGHT" ]; then
      echo "FAIL: malformed ready file" >&2
      exit 1
    fi
    LINE=""
    for _ in $(seq 1 40); do
      LINE="$("$WORK/window-probe" "$LAB_OWNER" | grep " number=$WINDOW " || true)"
      [ -n "$LINE" ] && break
      sleep 0.05
    done
    if [ -z "$LINE" ]; then
      echo "FAIL: window $WINDOW was not found for $LAB_OWNER" >&2
      exit 1
    fi
    BOUNDS="$(printf '%s\n' "$LINE" | sed -n 's/.*bounds=\(.*\)$/\1/p')"
    IFS=',' read -r BOUNDS_X BOUNDS_Y BOUNDS_W BOUNDS_H <<< "$BOUNDS"
    if ! awk -v bw="$BOUNDS_W" -v bh="$BOUNDS_H" -v ew="$WIDTH" -v eh="$HEIGHT" \
      'BEGIN { dw = bw - ew; if (dw < 0) dw = -dw; dh = bh - eh; if (dh < 0) dh = -dh; exit (dw <= 1.0 && dh <= 1.0) ? 0 : 1 }'; then
      echo "FAIL: window $WINDOW bounds ${BOUNDS_W}x${BOUNDS_H} do not match expected ${WIDTH}x${HEIGHT}" >&2
      exit 1
    fi
    if ! /usr/sbin/screencapture -x -l "$WINDOW" "$OUT/$SLUG.png"; then
      echo "FAIL: screencapture failed for $SLUG" >&2
      exit 1
    fi
    if [ ! -s "$OUT/$SLUG.png" ]; then
      echo "FAIL: capture $OUT/$SLUG.png is missing or empty" >&2
      exit 1
    fi
    printf 'index=%s\n' "$INDEX" > "$WORK/ack.tmp"
    mv -f "$WORK/ack.tmp" "$WORK/ack"
    rm -f "$WORK/ready"
    echo "PASS: captured $SLUG.png (${BOUNDS_W}x${BOUNDS_H}, window $WINDOW)"
    continue
  fi

  if ! kill -0 "$OPEN_PID" 2>/dev/null; then
    echo "FAIL: design lab exited before writing done" >&2
    exit 1
  fi
  if [ "$SECONDS" -ge "$DEADLINE" ]; then
    echo "FAIL: design lab timed out after 180s" >&2
    exit 1
  fi
  sleep 0.05
done

wait "$OPEN_PID" || true
OPEN_PID=""

if [ ! -s "$OUT/contact-sheet.png" ]; then
  echo "FAIL: contact-sheet.png is missing or empty" >&2
  exit 1
fi
if [ ! -s "$OUT/manifest.json" ]; then
  echo "FAIL: manifest.json is missing or empty" >&2
  exit 1
fi
if [ -f "$WORK/report.txt" ]; then
  cat "$WORK/report.txt"
fi
rm -rf "$WORK"
echo "Contact sheet: $OUT/contact-sheet.png"
echo "Manifest: $OUT/manifest.json"
echo "Output directory: $OUT"
