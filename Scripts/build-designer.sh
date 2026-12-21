#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

SWIFT="${VELA_SWIFT:-${SWIFT_BIN:-}}"
if [ -z "$SWIFT" ]; then
  if [ -x "$HOME/.local/share/vela-toolchain/usr/bin/swift" ]; then
    SWIFT="$HOME/.local/share/vela-toolchain/usr/bin/swift"
  else
    SWIFT="$(command -v swift || true)"
  fi
fi
if [ -z "$SWIFT" ] || [ ! -x "$SWIFT" ]; then
  echo "error: no Swift toolchain found. Set VELA_SWIFT or SWIFT_BIN to a swift binary." >&2
  exit 1
fi

echo "==> Using Swift: $SWIFT"
"$SWIFT" build -c release --product VelaDesigner

BIN_DIR="$("$SWIFT" build -c release --product VelaDesigner --show-bin-path)"
BIN="$BIN_DIR/VelaDesigner"
if [ ! -x "$BIN" ]; then
  echo "error: release binary not found at $BIN" >&2
  exit 1
fi

APP="dist/VelaDesigner.app"
CONTENTS="$APP/Contents"
rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
cp "$BIN" "$CONTENTS/MacOS/VelaDesigner"
chmod +x "$CONTENTS/MacOS/VelaDesigner"
cp Resources/DesignerInfo.plist "$CONTENTS/Info.plist"
if [ -f Resources/AppIcon.icns ]; then
  cp Resources/AppIcon.icns "$CONTENTS/Resources/AppIcon.icns"
fi

plutil -lint "$CONTENTS/Info.plist"
codesign --force --sign - --identifier dev.john.vela.designer \
  --requirements '=designated => identifier "dev.john.vela.designer"' \
  --timestamp=none "$APP"
codesign --verify --strict "$APP"

echo "Artifact: $PWD/$APP"
