#if DEBUG
import Foundation

/// Used only by debug builds launched with GROVE_PREVIEW=1, to review the interface offline.
enum SampleData {
    static func makeSpeedHistory(baseDown: Int64, baseUp: Int64, count: Int = 36) -> [SpeedSample] {
        let now = Date()
        return (0..<count).map { i in
            let wave = sin(Double(i) * 0.45) * 0.25 + cos(Double(i) * 0.22) * 0.15 + 1.0
            let down = Int64(max(0, Double(baseDown) * wave))
            let up = Int64(max(0, Double(baseUp) * (0.85 + cos(Double(i) * 0.35) * 0.2)))
            return SpeedSample(
                timestamp: now.addingTimeInterval(Double(i - count) * 2.0),
                downloadRate: down,
                uploadRate: up
            )
        }
    }

    static func makePieces(total: Int, completeFraction: Double, activeCount: Int = 6) -> [UInt8] {
        guard total > 0 else { return [] }
        let complete = Int(Double(total) * completeFraction)
        var arr = Array(repeating: UInt8(0), count: total)
        for i in 0..<total {
            if i < complete - activeCount / 2 {
                arr[i] = 2
            } else if i % 13 == 0 && Double(i) / Double(total) < completeFraction + 0.18 {
                arr[i] = 2
            } else if i >= complete && i < complete + activeCount && completeFraction < 1.0 {
                arr[i] = 1
            }
        }
        return arr
    }

    static func torrents() -> [TorrentItem] {
        let now = Date()
        let downloads = (NSHomeDirectory() as NSString).appendingPathComponent("Downloads")

        return [
            TorrentItem(
                id: "ubuntu-24-04-sample",
                name: "ubuntu-24.04.2-desktop-amd64.iso",
                state: .downloading,
                progress: 0.68,
                totalSize: 6_343_884_800,
                downloadedBytes: 4_313_841_664,
                uploadedBytes: 1_240_500_000,
                downloadRate: 14_800_000,
                uploadRate: 1_920_000,
                seedsConnected: 42,
                seedsTotal: 318,
                peersConnected: 11,
                peersTotal: 67,
                etaSeconds: 137,
                ratio: 0.29,
                queuePosition: 1,
                savePath: downloads,
                category: "Linux ISOs",
                dateAdded: now.addingTimeInterval(-1420),
                sequentialDownload: false,
                downloadLimitKBps: 0,
                uploadLimitKBps: 0,
                isFinished: false,
                everDownloaded: 4_313_841_664,
                seedingSeconds: 0,
                errorMessage: nil,
                pieceCount: 160,
                pieceStates: makePieces(total: 160, completeFraction: 0.68, activeCount: 8),
                files: [
                    TorrentFileEntry(id: 0, path: "ubuntu-24.04.2-desktop-amd64.iso", size: 6_343_884_800, downloaded: 4_313_841_664, priority: .high)
                ],
                trackers: [
                    TrackerEntry(id: "t1", url: "https://torrent.ubuntu.com/announce", tier: 0, status: "Working", peers: 140, seeds: 318, leechers: 67, message: "Announce OK"),
                    TrackerEntry(id: "t2", url: "https://ipv6.torrent.ubuntu.com/announce", tier: 0, status: "Working", peers: 58, seeds: 94, leechers: 21, message: "Announce OK")
                ],
                peers: [
                    PeerEntry(id: "p1", address: "203.0.113.42:51413", client: "qBittorrent 5.0", countryCode: "GB", downloadRate: 4_200_000, uploadRate: 320_000, progress: 1.0, flags: "d u H E"),
                    PeerEntry(id: "p2", address: "198.51.100.81:6881", client: "Transmission 4.0", countryCode: "DE", downloadRate: 3_150_000, uploadRate: 180_000, progress: 1.0, flags: "d H"),
                    PeerEntry(id: "p3", address: "192.0.2.19:59102", client: "libtorrent 2.0", countryCode: "US", downloadRate: 2_890_000, uploadRate: 510_000, progress: 0.84, flags: "d u X E")
                ],
                speedHistory: makeSpeedHistory(baseDown: 14_800_000, baseUp: 1_920_000)
            ),
            TorrentItem(
                id: "debian-12-sample",
                name: "debian-12.9.0-arm64-netinst.iso",
                state: .seeding,
                progress: 1.0,
                totalSize: 679_477_248,
                downloadedBytes: 679_477_248,
                uploadedBytes: 1_890_200_000,
                downloadRate: 0,
                uploadRate: 2_450_000,
                seedsConnected: 0,
                seedsTotal: 192,
                peersConnected: 7,
                peersTotal: 29,
                etaSeconds: nil,
                ratio: 2.78,
                queuePosition: 2,
                savePath: downloads,
                category: "Linux ISOs",
                dateAdded: now.addingTimeInterval(-28_800),
                sequentialDownload: false,
                downloadLimitKBps: 0,
                uploadLimitKBps: 0,
                isFinished: true,
                everDownloaded: 679_477_248,
                seedingSeconds: 0,
                errorMessage: nil,
                pieceCount: 120,
                pieceStates: Array(repeating: UInt8(2), count: 120),
                files: [
                    TorrentFileEntry(id: 0, path: "debian-12.9.0-arm64-netinst.iso", size: 679_477_248, downloaded: 679_477_248, priority: .normal)
                ],
                trackers: [
                    TrackerEntry(id: "d1", url: "http://bttracker.debian.org:6969/announce", tier: 0, status: "Working", peers: 29, seeds: 192, leechers: 14, message: "Announce OK")
                ],
                peers: [
                    PeerEntry(id: "dp1", address: "203.0.113.7:49210", client: "Deluge 2.1", countryCode: "NL", downloadRate: 0, uploadRate: 1_120_000, progress: 0.42, flags: "u X"),
                    PeerEntry(id: "dp2", address: "192.0.2.88:51413", client: "Grove 0.1", countryCode: "CA", downloadRate: 0, uploadRate: 840_000, progress: 0.71, flags: "u E")
                ],
                speedHistory: makeSpeedHistory(baseDown: 0, baseUp: 2_450_000)
            ),
            TorrentItem(
                id: "fedora-41-sample",
                name: "Fedora-Workstation-Live-aarch64-41-1.4",
                state: .downloading,
                progress: 0.34,
                totalSize: 2_516_582_400,
                downloadedBytes: 855_638_016,
                uploadedBytes: 124_000_000,
                downloadRate: 6_250_000,
                uploadRate: 410_000,
                seedsConnected: 19,
                seedsTotal: 144,
                peersConnected: 6,
                peersTotal: 32,
                etaSeconds: 265,
                ratio: 0.14,
                queuePosition: 3,
                savePath: downloads,
                category: "Linux ISOs",
                dateAdded: now.addingTimeInterval(-640),
                sequentialDownload: true,
                downloadLimitKBps: 0,
                uploadLimitKBps: 0,
                isFinished: false,
                everDownloaded: 855_638_016,
                seedingSeconds: 0,
                errorMessage: nil,
                pieceCount: 140,
                pieceStates: makePieces(total: 140, completeFraction: 0.34, activeCount: 7),
                files: [
                    TorrentFileEntry(id: 0, path: "Fedora-Workstation-Live-aarch64-41-1.4/Fedora-Workstation-Live-aarch64-41-1.4.iso", size: 2_516_500_000, downloaded: 855_555_616, priority: .high),
                    TorrentFileEntry(id: 1, path: "Fedora-Workstation-Live-aarch64-41-1.4/Fedora-Workstation-41-1.4-aarch64-CHECKSUM", size: 82_400, downloaded: 82_400, priority: .high)
                ],
                trackers: [
                    TrackerEntry(id: "f1", url: "https://torrent.fedoraproject.org:6969/announce", tier: 0, status: "Working", peers: 32, seeds: 144, leechers: 23, message: "Announce OK")
                ],
                peers: [
                    PeerEntry(id: "fp1", address: "198.51.100.14:6881", client: "qBittorrent 4.6", countryCode: "SE", downloadRate: 2_400_000, uploadRate: 190_000, progress: 1.0, flags: "d u H")
                ],
                speedHistory: makeSpeedHistory(baseDown: 6_250_000, baseUp: 410_000)
            ),
            TorrentItem(
                id: "blender-demo-sample",
                name: "Sprite Fright — Open Movie 4K Pack",
                state: .paused,
                progress: 0.52,
                totalSize: 4_831_838_208,
                downloadedBytes: 2_512_555_868,
                uploadedBytes: 420_000_000,
                downloadRate: 0,
                uploadRate: 0,
                seedsConnected: 0,
                seedsTotal: 41,
                peersConnected: 0,
                peersTotal: 8,
                etaSeconds: nil,
                ratio: 0.17,
                queuePosition: 4,
                savePath: downloads,
                category: "Creative",
                dateAdded: now.addingTimeInterval(-86_400),
                sequentialDownload: false,
                downloadLimitKBps: 0,
                uploadLimitKBps: 0,
                isFinished: false,
                everDownloaded: 2_512_555_868,
                seedingSeconds: 0,
                errorMessage: nil,
                pieceCount: 160,
                pieceStates: makePieces(total: 160, completeFraction: 0.52, activeCount: 0),
                files: [
                    TorrentFileEntry(id: 0, path: "SpriteFright/sprite_fright_4k.mkv", size: 4_120_000_000, downloaded: 2_142_000_000, priority: .normal),
                    TorrentFileEntry(id: 1, path: "SpriteFright/production_stills.zip", size: 711_838_208, downloaded: 370_555_868, priority: .low)
                ],
                trackers: [
                    TrackerEntry(id: "b1", url: "udp://tracker.opentrackr.org:1337/announce", tier: 0, status: "Paused", peers: 8, seeds: 41, leechers: 4, message: "Paused by user")
                ],
                peers: [],
                speedHistory: makeSpeedHistory(baseDown: 0, baseUp: 0)
            ),
            TorrentItem(
                id: "arch-sample",
                name: "archlinux-2026.12.01-x86_64.iso",
                state: .completed,
                progress: 1.0,
                totalSize: 1_195_376_640,
                downloadedBytes: 1_195_376_640,
                uploadedBytes: 2_390_753_280,
                downloadRate: 0,
                uploadRate: 0,
                seedsConnected: 0,
                seedsTotal: 410,
                peersConnected: 0,
                peersTotal: 19,
                etaSeconds: nil,
                ratio: 2.00,
                queuePosition: 5,
                savePath: downloads,
                category: "Linux ISOs",
                dateAdded: now.addingTimeInterval(-172_800),
                sequentialDownload: false,
                downloadLimitKBps: 0,
                uploadLimitKBps: 0,
                isFinished: true,
                everDownloaded: 1_195_376_640,
                seedingSeconds: 0,
                errorMessage: nil,
                pieceCount: 120,
                pieceStates: Array(repeating: UInt8(2), count: 120),
                files: [
                    TorrentFileEntry(id: 0, path: "archlinux-2026.12.01-x86_64.iso", size: 1_195_376_640, downloaded: 1_195_376_640, priority: .normal)
                ],
                trackers: [
                    TrackerEntry(id: "a1", url: "udp://tracker.openbittorrent.com:6969/announce", tier: 0, status: "Finished", peers: 19, seeds: 410, leechers: 12, message: "Ratio limit reached")
                ],
                peers: [],
                speedHistory: makeSpeedHistory(baseDown: 0, baseUp: 0)
            )
        ]
    }
}
#endif
