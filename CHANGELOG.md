# Changelog

All notable changes to Grove. Versions follow [Semantic Versioning](https://semver.org).

## [0.2.1] - 2027-01-01

Mac only.

### Changed

- Grove now runs on macOS 14 or later, instead of macOS 27 or later. It has only been tested on macOS 27.
- libtorrent and OpenSSL are built from their official source and are part of the program.

### Security

- Removed WebTorrent (WebRTC), which came with the previous build of libtorrent. Its connections do not follow "Use only this connection", and it can ask a Google server for your address. Grove no longer connects to browser-based peers.

## [0.2.0] - 2027-01-01

Mac only. Windows stays at 0.1.0.

### Added

- Grove stops sharing when a download finishes. Or share until a ratio, for a time, or until you stop it, for everything or for one torrent.
- Spanish, next to English.
- Inspector with information, files, and peers and trackers.
- Full menus with keyboard shortcuts, and sorting by column.
- Activity: what finished, stopped or failed since you opened Grove.
- Notification when a download finishes, with a button to keep sharing.
- Undo after removing a torrent from the list.
- New icon, with light and dark versions, and a matching menu bar icon.
- 16 automated tests, including a real transfer between two engines on the same Mac.

### Changed

- New design that follows Apple's Human Interface Guidelines: one sidebar, a transfer list with columns, and a standard Settings window, in light and dark mode.
- Deleting files now asks first and moves them to the Trash.
- Torrents that were already sharing in 0.1.0 keep sharing.
- macOS 27 or later is now stated as the requirement. 0.1.0 said macOS 14, but the libraries inside it already needed macOS 27.
- The Windows app now has its own copy of the engine bridge, in `windows/GroveBridge`.

### Fixed

- These settings were shown but did nothing: ratio and time limits, moving finished downloads, finding peers through other peers (PEX), and showing the menu bar icon.
- Resume data is saved completely before Grove quits.
- Transfers no longer start before your network settings are applied.

### Security

- 0.1.0 wrote magnet links to `~/Library/Logs/Grove/debug.log`. Grove no longer writes that file. Updating does not delete the old one, so you can delete it yourself.
- The proxy password moved from a settings file to the Keychain.

### Removed

- Feeds (RSS), which never downloaded anything. It may return when it works.
- Clear glass, Focus mode, the command palette and the piece map.

## [0.1.0] - 2026-12-28

- First public version, for Mac and Windows: libtorrent engine, magnet links with file selection, use of a single network connection, `.torrent` creation, watched folder and menu bar icon.

[0.2.1]: https://github.com/ricaan/Grove/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/ricaan/Grove/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/ricaan/Grove/releases/tag/v0.1.0
