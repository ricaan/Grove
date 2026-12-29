# Contributing to Grove

Thanks for taking a look at Grove!

## Development Setup

### macOS
- macOS 14+ (tested on Apple Silicon)
- Xcode Command Line Tools / Swift 5.10+
- Homebrew dependencies: `libtorrent-rasterbar`, `boost`, `openssl`

Build and package the self-contained `.app` bundle:

```bash
./scripts/build_app.sh
open build/Grove.app
```

### Windows
- Windows 10/11 (x64 or ARM64)
- .NET 8 SDK (WinUI 3 app)
- Visual Studio C++ tools, CMake, and `vcpkg` (`libtorrent:x64-windows`) only when modifying `Sources/GroveBridge/`
- Inno Setup 6 (optional, for `windows/installer/Grove.iss`)

Publish the WinUI 3 app (keep `<EnableMsixTooling>true</EnableMsixTooling>` so `resources.pri` is generated):

```powershell
dotnet publish windows/Grove.Windows/Grove.Windows.csproj -c Release -r win-x64 --self-contained true -p:Platform=x64 -p:WindowsAppSDKSelfContained=true -o dist/Grove-windows-x64
```

## Guidelines
- Keep the Swift/C# ↔ C++ boundary narrow and pure C inside `Sources/GroveBridge/include/TorrentBridge.h`.
- Never expose Boost or STL headers directly to Swift or C#.
- Do not commit runtime state (`*.fastresume`, `session.state`, `metadata.json`, `*.log`) or build artifacts (`dist/`, `build/`, `bin/`, `obj/`).
- Test networking and download changes with legal torrents (such as official Linux ISOs).
