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
"$SWIFT" build -c release --product Vela

BIN_DIR="$("$SWIFT" build -c release --product Vela --show-bin-path)"
BIN="$BIN_DIR/Vela"
if [ ! -x "$BIN" ]; then
  echo "error: release binary not found at $BIN" >&2
  exit 1
fi

APP="dist/Vela.app"
CONTENTS="$APP/Contents"
rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
cp "$BIN" "$CONTENTS/MacOS/Vela"
chmod +x "$CONTENTS/MacOS/Vela"
cp Resources/Info.plist "$CONTENTS/Info.plist"
if [ -f Resources/AppIcon.icns ]; then
  cp Resources/AppIcon.icns "$CONTENTS/Resources/AppIcon.icns"
fi

plutil -lint "$CONTENTS/Info.plist"
# Ad-hoc signing normally embeds a cdhash-only designated requirement, so every rebuild
# invalidates an Accessibility grant and can leave tccd holding a stale cached identity.
# An identifier-based designated requirement keeps the grant stable across local rebuilds.
codesign --force --sign - --identifier dev.john.vela \
  --requirements '=designated => identifier "dev.john.vela"' \
  --timestamp=none "$APP"
codesign --verify --strict "$APP"

DESIGNER_APP="dist/VelaDesigner.app"
DESIGNER_CONTENTS="$DESIGNER_APP/Contents"
rm -rf "$DESIGNER_APP"
mkdir -p "$DESIGNER_CONTENTS/MacOS" "$DESIGNER_CONTENTS/Resources"
cp "$BIN" "$DESIGNER_CONTENTS/MacOS/VelaDesigner"
chmod +x "$DESIGNER_CONTENTS/MacOS/VelaDesigner"
cp Resources/DesignerInfo.plist "$DESIGNER_CONTENTS/Info.plist"
if [ -f Resources/AppIcon.icns ]; then
  cp Resources/AppIcon.icns "$DESIGNER_CONTENTS/Resources/AppIcon.icns"
fi
plutil -lint "$DESIGNER_CONTENTS/Info.plist"
codesign --force --sign - --identifier dev.john.vela.designer \
  --requirements '=designated => identifier "dev.john.vela.designer"' \
  --timestamp=none "$DESIGNER_APP"
codesign --verify --strict "$DESIGNER_APP"

echo "Artifact: $PWD/$APP"
echo "Artifact: $PWD/$DESIGNER_APP"
