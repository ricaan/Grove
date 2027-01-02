#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

echo "Building Grove (release)..."
swift build -c release

FINAL_DIR="$ROOT_DIR/build/Grove.app"
# Assembled and signed outside the project: in a folder synced by iCloud, Finder keeps
# adding attributes that codesign rejects.
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
APP_DIR="$WORK_DIR/Grove.app"
FW_DIR="$APP_DIR/Contents/Frameworks"
MACOS_BIN="$APP_DIR/Contents/MacOS/Grove"

mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources" "$FW_DIR"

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

echo "Bundling non-system dylibs into Contents/Frameworks..."
python3 - "$MACOS_BIN" "$FW_DIR" <<'PY'
import os, shutil, subprocess, sys
from collections import deque

main_bin = sys.argv[1]
fw_dir = sys.argv[2]

def otool_deps(path):
    out = subprocess.check_output(["otool", "-L", path], text=True)
    deps = []
    for line in out.splitlines()[1:]:
        dep = line.strip().split(" (", 1)[0]
        if dep:
            deps.append(dep)
    return deps

def is_homebrew_dep(dep):
    return dep.startswith("/opt/homebrew/") or dep.startswith("/usr/local/")

seen = {}
queue = deque([main_bin])

while queue:
    current = queue.popleft()
    for dep in otool_deps(current):
        if not is_homebrew_dep(dep):
            continue
        real = os.path.realpath(dep)
        base = os.path.basename(dep)
        if base not in seen:
            dst = os.path.join(fw_dir, base)
            shutil.copy2(real, dst)
            os.chmod(dst, 0o755)
            seen[base] = (dep, dst)
            queue.append(dst)
            print(f"  Copied {base}")

# Rewrite install names and references for bundled dylibs
for base, (orig_dep, dst) in seen.items():
    subprocess.check_call(["install_name_tool", "-id", f"@rpath/{base}", dst])
    for dep in otool_deps(dst):
        if is_homebrew_dep(dep):
            dep_base = os.path.basename(dep)
            subprocess.check_call(["install_name_tool", "-change", dep, f"@rpath/{dep_base}", dst])

# Rewrite references in main executable
for dep in otool_deps(main_bin):
    if is_homebrew_dep(dep):
        dep_base = os.path.basename(dep)
        subprocess.check_call(["install_name_tool", "-change", dep, f"@rpath/{dep_base}", main_bin])

# Remove Homebrew rpaths if present and add @executable_path/../Frameworks
load_cmds = subprocess.check_output(["otool", "-l", main_bin], text=True)
lines = load_cmds.splitlines()
rpaths = []
for i, line in enumerate(lines):
    if "cmd LC_RPATH" in line:
        for j in range(i + 1, min(i + 5, len(lines))):
            if lines[j].strip().startswith("path "):
                rp = lines[j].strip().split(" ", 1)[1].split(" (offset", 1)[0]
                rpaths.append(rp)
                break

for rp in rpaths:
    if rp.startswith("/opt/homebrew") or rp.startswith("/usr/local"):
        subprocess.call(["install_name_tool", "-delete_rpath", rp, main_bin], stderr=subprocess.DEVNULL)

if "@executable_path/../Frameworks" not in rpaths:
    subprocess.check_call(["install_name_tool", "-add_rpath", "@executable_path/../Frameworks", main_bin])

print(f"Bundled {len(seen)} dylib(s) cleanly.")
PY

# SwiftPM records the deployment target as the SDK, and macOS then draws the app in
# compatibility mode: old controls and hard black dividers. Record the SDK really used.
SDK_VERSION="$(DEVELOPER_DIR="$(xcode-select -p)" xcrun --sdk macosx --show-sdk-version)"
vtool -set-build-version macos 14.0 "$SDK_VERSION" -replace -output "$MACOS_BIN" "$MACOS_BIN"
echo "Built with SDK $SDK_VERSION"

# The app cannot run on a macOS older than the one its libraries were built for.
MIN_OS="$(for f in "$MACOS_BIN" "$FW_DIR"/*.dylib; do vtool -show-build "$f" | awk '/minos/ {print $2}'; done | sort -V | tail -1)"
plutil -replace LSMinimumSystemVersion -string "$MIN_OS" "$APP_DIR/Contents/Info.plist"
echo "Requires macOS $MIN_OS or later"

xattr -cr "$APP_DIR" # codesign rejects Finder attributes copied from the sources
echo "Ad-hoc signing bundled Frameworks and Grove.app..."
for f in "$FW_DIR"/*.dylib; do
    codesign --force --sign - "$f"
done
codesign --force --deep --sign - "$APP_DIR"

codesign --verify --deep --strict "$APP_DIR"

mkdir -p "$ROOT_DIR/build"
rm -rf "$FINAL_DIR"
ditto "$APP_DIR" "$FINAL_DIR"
echo "Built self-contained $FINAL_DIR"
