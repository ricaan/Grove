# Contributing to Grove

Thanks for taking a look at Grove!

## Development Setup
- macOS 14+ (tested on Apple Silicon)
- Xcode Command Line Tools / Swift 5.10+
- Homebrew dependencies: `libtorrent-rasterbar`, `boost`, `openssl`

Build and package the self-contained `.app` bundle:

```bash
./scripts/build_app.sh
open build/Grove.app
```

## Guidelines
- Keep the Swift ↔ C++ boundary narrow and pure C inside `Sources/GroveBridge/include/TorrentBridge.h`.
- Never expose Boost or STL headers directly to Swift.
- Do not commit runtime state (`*.fastresume`, `session.state`, `metadata.json`, `*.log`) or build artifacts.
- Test networking and download changes with legal torrents (such as official Linux ISOs).
