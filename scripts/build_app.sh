#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

[ -f .deps/lib/libtorrent-rasterbar.a ] || scripts/build_deps.sh

echo "Building Grove (release)..."
swift build -c release

FINAL_DIR="$ROOT_DIR/build/Grove.app"
# Assembled and signed outside the project: in a folder synced by iCloud, Finder keeps
# adding attributes that codesign rejects.
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
APP_DIR="$WORK_DIR/Grove.app"
MACOS_BIN="$APP_DIR/Contents/MacOS/Grove"

mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

BIN_PATH="$(swift build -c release --show-bin-path)/Grove"
cp "$BIN_PATH" "$MACOS_BIN"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
RES_DIR="$APP_DIR/Contents/Resources"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$ROOT_DIR"/Resources/MenuBarIcon*.png "$RES_DIR/"
cp "$ROOT_DIR/LICENSE" "$ROOT_DIR/THIRD_PARTY_LICENSES.txt" "$RES_DIR/"
xcrun xcstringstool compile "$ROOT_DIR/Resources/Localizable.xcstrings" --output-directory "$RES_DIR"
xcrun xcstringstool compile "$ROOT_DIR/Resources/InfoPlist.xcstrings" --output-directory "$RES_DIR"

# Layered icon with light and dark versions. Only Assets.car is kept: the .icns has hand-drawn small sizes.
ICON_TMP="$(mktemp -d)"
xcrun actool "$ROOT_DIR/Resources/AppIcon.icon" --compile "$ICON_TMP" --platform macosx \
    --minimum-deployment-target 14.0 --app-icon AppIcon \
    --output-partial-info-plist "$ICON_TMP/partial.plist" > /dev/null
cp "$ICON_TMP/Assets.car" "$RES_DIR/"
rm -rf "$ICON_TMP"

# Everything except macOS itself must be inside the program.
if otool -L "$MACOS_BIN" | tail -n +2 | grep -vE '^[[:space:]]+(/usr/lib/|/System/Library/)'; then
    echo "error: Grove depends on the libraries above, which other Macs do not have" >&2
    exit 1
fi

# SwiftPM records the deployment target as the SDK, and macOS then draws the app in
# compatibility mode: old controls and hard black dividers. Record the SDK really used.
SDK_VERSION="$(DEVELOPER_DIR="$(xcode-select -p)" xcrun --sdk macosx --show-sdk-version)"
vtool -set-build-version macos 14.0 "$SDK_VERSION" -replace -output "$MACOS_BIN" "$MACOS_BIN"
echo "Built with SDK $SDK_VERSION"

xattr -cr "$APP_DIR" # codesign rejects Finder attributes copied from the sources
echo "Ad-hoc signing Grove.app..."
codesign --force --sign - "$APP_DIR"

codesign --verify --deep --strict "$APP_DIR"

mkdir -p "$ROOT_DIR/build"
rm -rf "$FINAL_DIR"
ditto "$APP_DIR" "$FINAL_DIR"
echo "Built self-contained $FINAL_DIR"
