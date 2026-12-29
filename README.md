# Grove

A native macOS BitTorrent client built with **SwiftUI**, **AppKit**, and **`libtorrent-rasterbar`** by [Anderss Labs](https://andersslabs.com).

No ads, no tracking, no Electron — just real macOS frosted glass, a self-contained app bundle, and a narrow C-ABI bridge to `libtorrent-rasterbar`.

![Grove with real macOS behind-window frosted glass](docs/screenshots/grove-glass.png)

## Features

### Working & Verified
- **Real `libtorrent-rasterbar` engine** (via a thin pure-C ABI bridge in `Sources/GroveBridge/`)
- **Self-contained `.app` bundle** — `scripts/build_app.sh` bundles `libtorrent-rasterbar`, `libssl`, and `libcrypto` into `Contents/Frameworks/`, rewrites install names to `@rpath/`, removes Homebrew links, and ad-hoc signs the bundle
- **Native frosted glass UI** — non-opaque window with real `.behindWindow` `NSVisualEffectView` blending on the icon rail and sidebar, solid near-black content area, `Clear glass` and `Focus mode` toggles, and a `⌘K` command palette
- **Add transfers** by `.torrent` file, `magnet:` link, URL, drag-and-drop, or file/URL association
- **Metadata-first magnet flow** — magnets default to fetching metadata with `default_dont_download` so zero content bytes are written until you pick files in `MagnetFileSelectionSheet`; rows with all files skipped display a **Choose files** pill button
- **Fail-closed network interface binding** — when a bound interface (other than `Any`) is configured and goes offline (at launch or runtime), Grove binds to loopback, disables DHT/LSD/UPnP/NAT-PMP, and pauses the session so no traffic can leak. With `Any` selected, fail-closed is off
- **Periodic crash-safe resume** — saves `session.state` and `.fastresume` files every 20 seconds (plus on add, metadata receipt, completion, and quit) under `~/Library/Application Support/Grove/`
- **Core controls** — pause, resume, force recheck, remove (keep or delete files), queue ordering, sequential download, per-file priority
- **Inspection panels** — floating glass flyout with Overview, Files, Trackers, Peers, Pieces Map, and Speed Sparkline tabs
- **`.torrent` creator** — package local files or folders using `libtorrent`
- **Menu bar popover & Dock policy** — keeps running in the menu bar when the window closes, shows the Dock icon while the main window is open, and hides it when closed
- **Watch folder & sleep prevention** — scans a configured folder for `.torrent` files and holds an `IOPMAssertion` while transfers are active
- **Error visibility & diagnostics** — Add sheet displays errors (including duplicates) instead of closing silently, and writes diagnostic logs to `~/Library/Logs/Grove/debug.log`

### In Progress / Not Finished Yet
- **RSS HTTP polling & regex auto-download** — UI view and persistence models exist (empty by default on first run), but active feed fetching and auto-adding matched items are not yet wired
- **Move-on-completion execution** — storage move bridge API and settings exist, not yet invoked automatically on `torrent_finished_alert`
- **Per-torrent seeding ratio / time enforcement** — settings exist in UI, automatic stop enforcement is not yet wired in the poll loop
- **Inline tag & per-torrent speed-limit editor** — supported in model/bridge, not yet exposed in the flyout panel
- **Developer ID signing / notarization** — builds are ad-hoc signed locally; `SMAppService` launch-at-login and `UNUserNotificationCenter` require a signed app bundle to work reliably across systems

## Architecture

```text
SwiftUI / AppKit UI (macOS 14+)
  ├─ Main Window (Rail + Sidebar + Torrent List + Floating Flyout)
  ├─ Menu Bar Extra Popover & ⌘K Command Palette
  └─ Add, Create .torrent, File Picker & Settings Sheets
          │
          ▼  (@Observable, @MainActor)
     TorrentStore  ←── Persistence, Watch Folder, Sleep Assertion, VPN Monitor
          │
          ▼  (Serial queue, Sendable snapshots @ ~1 Hz)
   LibtorrentEngine
          │
          ▼  (Pure C ABI — no Boost/STL headers exposed to Swift)
  GroveBridge (TorrentBridge.h / .cpp)
          │
          ▼
   libtorrent-rasterbar 2.1.x  (bundled in Grove.app/Contents/Frameworks)
```

Using a narrow C-ABI shim keeps Swift decoupled from Boost/C++ templates and lets all C++ exceptions be caught cleanly at the boundary.

## Requirements

- **macOS 14.0+** (Apple Silicon tested)
- **Xcode / Command Line Tools** (Swift 5.10+)
- **Homebrew** packages (build-time only; runtime dylibs are bundled into `Grove.app`):
  ```bash
  brew install libtorrent-rasterbar boost openssl
  ```

## Build & Run

```bash
./scripts/build_app.sh
open build/Grove.app
```

To regenerate the app icon:

```bash
swift scripts/generate_icon.swift Resources/AppIcon-1024.png
```

## Windows (WinUI 3)

A native Windows 11 port lives in `windows/Grove.Windows/` (C# + WinUI 3 with **Mica/Acrylic** backdrop), reusing the exact same `Sources/GroveBridge/` C ABI via `P/Invoke` (`GroveBridge.dll`).

### Automated Builds
Every push affecting `Sources/GroveBridge/` or `windows/` triggers the **`Build Windows (WinUI 3)`** GitHub Actions workflow, which installs `libtorrent` via `vcpkg`, compiles `GroveBridge.dll` with CMake, publishes `Grove.Windows`, bundles all runtime DLLs, and uploads `Grove-windows-x64.zip` as an artifact.

### Local Build (Windows 10/11)
```powershell
vcpkg install libtorrent:x64-windows
cmake -S Sources/GroveBridge -B build-win-bridge -A x64 -DCMAKE_TOOLCHAIN_FILE="$env:VCPKG_ROOT/scripts/buildsystems/vcpkg.cmake"
cmake --build build-win-bridge --config Release
dotnet publish windows/Grove.Windows/Grove.Windows.csproj -c Release -r win-x64 --self-contained true -p:Platform=x64 -o dist/Grove-windows-x64
```

## Project Layout

```text
Package.swift
Resources/
  Info.plist            # Bundle ID (app.grove.torrent), .torrent & magnet: associations
  AppIcon.icns          # Original Grove app icon
scripts/
  build_app.sh          # Release build + dylib bundling + install_name_tool + ad-hoc codesign
  generate_icon.swift   # CoreGraphics icon generator
Sources/
  GroveBridge/          # Pure C ABI header, modulemap, and C++ libtorrent shim
  Grove/
    Engine/             # Swift wrapper around GroveBridge
    Models/             # Value types, formatters, settings
    Services/           # Persistence, sleep assertion, interface monitor, logging
    State/              # @Observable @MainActor TorrentStore
    Theme/              # Palette, NSVisualEffectView (.behindWindow), window configurator
    Views/              # Rail, sidebar, list, flyout, menu bar popover, sheets
```

## Runtime Data & Logs

- State & resume data: `~/Library/Application Support/Grove/`
- Diagnostic log: `~/Library/Logs/Grove/debug.log`

## Disclaimer

Grove is a general-purpose BitTorrent client. Only download and share content you have the legal right to access (for example, official Linux ISO distributions).

## License

[MIT](LICENSE) — © [Anderss Labs](https://andersslabs.com)
