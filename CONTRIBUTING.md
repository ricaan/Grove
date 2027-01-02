# Contributing to Grove

Thanks for taking a look at Grove!

## Development Setup

### macOS
- macOS on Apple Silicon, recent enough for Xcode 27
- Xcode 27
- Homebrew dependencies: `boost`, `cmake`, `ninja`. `scripts/build_deps.sh` builds libtorrent and OpenSSL for macOS 14

Build and package the self-contained `.app` bundle:

```bash
./scripts/build_app.sh
open build/Grove.app
swift test
```

Text lives in `Resources/Localizable.xcstrings`. Every new string needs English and Spanish.

### Windows
- Windows 10/11 (x64 or ARM64)
- .NET 8 SDK (WinUI 3 app)
- Visual Studio C++ tools, CMake, and `vcpkg` (`libtorrent:x64-windows`) only when modifying `windows/GroveBridge/`
- Inno Setup 6 (optional, for `windows/installer/Grove.iss`)

Publish the WinUI 3 app (keep `<EnableMsixTooling>true</EnableMsixTooling>` so `resources.pri` is generated):

```powershell
dotnet publish windows/Grove.Windows/Grove.Windows.csproj -c Release -r win-x64 --self-contained true -p:Platform=x64 -p:WindowsAppSDKSelfContained=true -o dist/Grove-windows-x64
```

Full local build:
```powershell
# 1. Native bridge (only needed when windows/GroveBridge/ changes)
vcpkg install libtorrent:x64-windows
cmake -S windows/GroveBridge -B build-win-bridge -A x64 -DCMAKE_TOOLCHAIN_FILE="$env:VCPKG_ROOT/scripts/buildsystems/vcpkg.cmake"
cmake --build build-win-bridge --config Release

# 2. WinUI 3 app (requires .NET 8 SDK; EnableMsixTooling=true generates resources.pri)
dotnet publish windows/Grove.Windows/Grove.Windows.csproj `
  -c Release -r win-x64 --self-contained true `
  -p:Platform=x64 -p:WindowsAppSDKSelfContained=true `
  -o dist/Grove-windows-x64

# 3. Copy GroveBridge.dll + vcpkg runtime DLLs + MSVC runtime DLLs into dist/Grove-windows-x64/

# 4. Build installer .exe (optional, requires Inno Setup 6)
& "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe" windows\installer\Grove.iss
```

## Guidelines
- Keep the Swift/C# ↔ C++ boundary narrow and pure C inside `TorrentBridge.h`. The Mac app uses `Sources/GroveBridge` and the Windows app uses `windows/GroveBridge`.
- Interface changes follow Apple's [Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines).
- Never expose Boost or STL headers directly to Swift or C#.
- Do not commit runtime state (`*.fastresume`, `session.state`, `metadata.json`, `*.log`) or build artifacts (`dist/`, `build/`, `bin/`, `obj/`).
- Test networking and download changes with legal torrents (such as official Linux ISOs).
