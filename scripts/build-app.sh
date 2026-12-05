#!/usr/bin/env bash
# Builds Saymuse.app into ./build. Usage:
#   scripts/build-app.sh            # release build → build/Saymuse.app
#   scripts/build-app.sh --install  # …and copy it to /Applications (or ~/Applications)
#   scripts/build-app.sh --debug    # faster debug build
#
# Signing: uses $SAYMUSE_SIGN_IDENTITY if set, else the first "Apple Development" identity in
# your keychain, else ad-hoc. A stable identity keeps macOS's Microphone/Accessibility grants
# across rebuilds; with ad-hoc signing you'll need to re-grant Accessibility after each build.
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG=release
INSTALL=0
for arg in "$@"; do
  case "$arg" in
    --debug) CONFIG=debug ;;
    --install) INSTALL=1 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

echo "▸ swift build -c $CONFIG"
swift build -c "$CONFIG" --arch arm64
BIN="$(swift build -c "$CONFIG" --arch arm64 --show-bin-path)/Saymuse"

APP=build/Saymuse.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Saymuse"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

IDENTITY="${SAYMUSE_SIGN_IDENTITY:-}"
if [[ -z "$IDENTITY" ]]; then
  IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development/ {print $2; exit}')"
fi
if [[ -z "$IDENTITY" ]]; then
  IDENTITY="-"
  echo "▸ signing ad-hoc (no Apple Development identity found)"
else
  echo "▸ signing with: $IDENTITY"
fi
codesign --force --deep --sign "$IDENTITY" "$APP"
codesign --verify --strict "$APP"
echo "▸ built $APP"

if [[ $INSTALL == 1 ]]; then
  DEST=/Applications
  [[ -w $DEST ]] || DEST="$HOME/Applications"
  mkdir -p "$DEST"
  pkill -x Saymuse 2>/dev/null || true
  rm -rf "$DEST/Saymuse.app"
  cp -R "$APP" "$DEST/"
  echo "▸ installed $DEST/Saymuse.app"
fi
