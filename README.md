# Grove: a native BitTorrent client for Mac and Windows

Grove is a free, open-source BitTorrent client for macOS, with a Windows version. It looks and works like a Mac app, lets you choose files before downloading, and stops sharing when a download finishes. No ads, no account, no telemetry.

**[Download for Mac (0.2.1)](https://github.com/ricaan/Grove/releases/tag/v0.2.1)** · **[Download for Windows (0.1.0)](https://github.com/ricaan/Grove/releases/tag/v0.1.0)** · **[Website](https://andersslabs.com/apps/grove/)** · **[Changelog](CHANGELOG.md)** · **[En español](#en-español)**

![Grove, a native BitTorrent client for Mac, with the sidebar, the transfer list and the inspector](docs/screenshots/grove-mac-light.png)

## What it does

- **Stops sharing when it finishes.** At 100% Grove stops uploading and the files stay on your Mac. You can also share until a ratio, for a time, or until you stop it, for everything or for a single torrent. BitTorrent still uploads parts of the file while you download.
- **Choose files first.** A magnet link gets the list of files before it downloads any of them. You can skip files or change their priority later.
- **Can depend on your VPN.** Tell Grove to use only one network connection. If that connection drops, all traffic stops until it returns.
- **Made like a Mac app.** Sidebar, sortable list, inspector, full menus, keyboard shortcuts, light and dark mode, and a menu bar icon. In English and Spanish.
- **Safe to remove.** Taking a torrent off the list can be undone and never touches its files. Deleting files asks first and moves them to the Trash.
- **Speed limits and a slow mode** that can follow a schedule, and limits for how many transfers run at once.
- **Folders.** Move finished downloads, or add every new `.torrent` file that appears in a folder.
- **Creates `.torrent` files** from a file or a folder.
- **Proxy support** (SOCKS5 and HTTP). On the Mac, the password is kept in the Keychain.

The list above describes Grove 0.2.1 for Mac. The Windows version is still 0.1.0 and does not have all of it: see [Windows](#windows).

| Dark mode | Settings |
|---|---|
| ![Grove for Mac in dark mode](docs/screenshots/grove-mac-dark.png) | ![Sharing settings in Grove: stop sharing when a download finishes](docs/screenshots/grove-mac-sharing.png) |
| **Peers and trackers** | **Activity** |
| ![Peers and trackers of a torrent in Grove for Mac](docs/screenshots/grove-mac-peers.png) | ![Activity in Grove: what finished, stopped or failed](docs/screenshots/grove-mac-activity.png) |

## Install on a Mac

Needs Apple Silicon and **macOS 14 or later**.

1. Download `Grove-0.2.1-macOS-arm64.zip` from [Releases](https://github.com/ricaan/Grove/releases/tag/v0.2.1), unzip it and move `Grove.app` to Applications.
2. Open it. Grove is not notarized by Apple, so macOS blocks it the first time.
3. Go to **System Settings → Privacy & Security** and click **Open Anyway**.

Coming from 0.1.0? Quit it first. Grove opens your existing list, and torrents that were already sharing keep sharing.

## Privacy

Grove has no account, ads, analytics or telemetry. Your list and settings are saved in `~/Library/Application Support/Grove/`, and errors go to the system log without names or links.

BitTorrent is a peer-to-peer protocol: other people in the same torrent, and its trackers, can see your IP address. Choosing one network connection in Settings → Privacy stops traffic if it drops, but it does not hide your address by itself.

## Build it yourself

Needs Apple Silicon, Xcode 27 and Homebrew.

```bash
brew install boost cmake ninja
./scripts/build_app.sh
open build/Grove.app
```

The first time, `build_app.sh` downloads the official source of libtorrent and OpenSSL, checks it, and builds it for macOS 14 in `.deps` (a few minutes). Both end up inside the program, which is signed for local use.

Run the tests with `swift test`, after the first build. One of them downloads a file between two engines on your own Mac, without using the internet.

## How it is built

```text
SwiftUI views  →  TorrentStore  →  LibtorrentEngine  →  GroveBridge (C)  →  libtorrent-rasterbar 2.1
```

| Folder | Contents |
|---|---|
| `Sources/Grove` | The Mac app, in SwiftUI |
| `Sources/GroveBridge` | C interface to libtorrent for the Mac app |
| `Resources` | Icon, text in English and Spanish, `Info.plist` |
| `Tests` | Sharing rules, settings, Trash and a real transfer |
| `windows` | The Windows app (C#, WinUI 3), its own copy of the bridge and the installer |

## Windows

The Windows app is at version 0.1.0, for Windows 10 and 11 (x64). It uses the same libtorrent engine and lets you choose files first and use a single network connection. It does not yet have the new design, the sharing rules or the Spanish text.

![Grove for Windows 11](docs/screenshots/grove-windows.png)

The installer is not signed. If SmartScreen warns you, click **More info → Run anyway**. Steps to build it are in [CONTRIBUTING](CONTRIBUTING.md).

## Not done yet

- RSS feeds
- Notarization by Apple and a signed Windows installer
- Intel Macs
- The 0.2.0 changes on Windows

## En español

Grove es un cliente BitTorrent gratis y de código abierto para Mac, con una versión para Windows. La app para Mac está en español e inglés.

- **Deja de compartir al terminar.** Al llegar al 100 % deja de subir y los archivos se quedan en tu Mac. También puedes compartir hasta un ratio, durante un tiempo o hasta que lo detengas.
- **Elige los archivos antes de descargar**, también con enlaces magnet.
- **Puede depender de tu VPN:** si se desconecta la conexión que elegiste, se detiene todo el tráfico.
- **Sin anuncios, cuenta ni telemetría.**

Necesita Apple Silicon y macOS 14 o posterior. Como Apple no la ha notarizado, la primera vez ve a **Ajustes del Sistema → Privacidad y seguridad** y haz clic en **Abrir igualmente**. Más información en [andersslabs.com/es/apps/grove](https://andersslabs.com/es/apps/grove/).

## Use it legally

Only download and share content you have the right to, such as Linux distributions and open movies.

## License

[MIT](LICENSE), © [Anderss Labs](https://andersslabs.com). Grove includes libtorrent-rasterbar and OpenSSL: see [THIRD_PARTY_LICENSES](THIRD_PARTY_LICENSES.txt).
