#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

echo "Building Grove (release)..."
swift build -c release

APP_DIR="$ROOT_DIR/build/Grove.app"
FW_DIR="$APP_DIR/Contents/Frameworks"
MACOS_BIN="$APP_DIR/Contents/MacOS/Grove"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources" "$FW_DIR"

BIN_PATH="$(swift build -c release --show-bin-path)/Grove"
cp "$BIN_PATH" "$MACOS_BIN"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
if [ -f "$ROOT_DIR/Resources/AppIcon.icns" ]; then
    cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
fi
if [ -f "$ROOT_DIR/Resources/backdrop.png" ]; then
    cp "$ROOT_DIR/Resources/backdrop.png" "$APP_DIR/Contents/Resources/backdrop.png"
fi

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

echo "Ad-hoc signing bundled Frameworks and Grove.app..."
for f in "$FW_DIR"/*.dylib; do
    codesign --force --sign - "$f"
done
codesign --force --deep --sign - "$APP_DIR"

echo "Built self-contained $APP_DIR"
