import Foundation

// MARK: - Navigation & Filters

enum RailSection: String, CaseIterable, Identifiable, Sendable {
    case transfers
    case queue
    case rss
    case activity
    case alerts

    var id: String { rawValue }

    var title: String {
        switch self {
        case .transfers: return "Transfers"
        case .queue: return "Queue"
        case .rss: return "Feeds"
        case .activity: return "Stats"
        case .alerts: return "Alerts"
        }
    }

    var systemImage: String {
        switch self {
        case .transfers: return "square.stack.3d.up"
        case .queue: return "list.number"
        case .rss: return "dot.radiowaves.left.and.right"
        case .activity: return "chart.line.uptrend.xyaxis"
        case .alerts: return "bell"
        }
    }
}

enum SidebarFilter: Hashable, Identifiable, Sendable {
    case all
    case downloading
    case seeding
    case completed
    case paused
    case category(String)

    var id: String {
        switch self {
        case .all: return "all"
        case .downloading: return "downloading"
        case .seeding: return "seeding"
        case .completed: return "completed"
        case .paused: return "paused"
        case .category(let name): return "cat:\(name)"
        }
    }

    var title: String {
        switch self {
        case .all: return "All"
        case .downloading: return "Downloading"
        case .seeding: return "Seeding"
        case .completed: return "Completed"
        case .paused: return "Paused"
        case .category(let name): return name
        }
    }

    var systemImage: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .downloading: return "arrow.down.circle"
        case .seeding: return "arrow.up.circle"
        case .completed: return "checkmark.circle"
        case .paused: return "pause.circle"
        case .category: return "folder"
        }
    }
}

enum TorrentSortOrder: String, CaseIterable, Identifiable, Sendable {
    case queuePosition = "Queue Order"
    case name = "Name"
    case progress = "Progress"
    case downloadSpeed = "Download Speed"
    case uploadSpeed = "Upload Speed"
    case size = "Size"
    case ratio = "Ratio"
    case dateAdded = "Date Added"

    var id: String { rawValue }
}

// MARK: - Torrent State & Priorities

enum TorrentState: String, Codable, Sendable {
    case downloading
    case seeding
    case completed
    case paused
    case checking
    case fetchingMetadata
    case queued
    case stopped
    case error

    var displayLabel: String {
        switch self {
        case .downloading: return "Downloading"
        case .seeding: return "Seeding"
        case .completed: return "Completed"
        case .paused: return "Paused"
        case .checking: return "Checking"
        case .fetchingMetadata: return "Metadata"
        case .queued: return "Queued"
        case .stopped: return "Stopped"
        case .error: return "Error"
        }
    }
}

enum FilePriority: Int, Codable, CaseIterable, Identifiable, Sendable {
    case skip = 0
    case low = 1
    case normal = 4
    case high = 7

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .skip: return "Skip"
        case .low: return "Low"
        case .normal: return "Normal"
        case .high: return "High"
        }
    }
}

// MARK: - Entities

struct TorrentFileEntry: Identifiable, Hashable, Codable, Sendable {
    let id: Int
    var path: String
    var size: Int64
    var downloaded: Int64
    var priority: FilePriority

    var fileName: String {
        (path as NSString).lastPathComponent
    }

    var progress: Double {
        guard size > 0 else { return 0 }
        return min(1.0, Double(downloaded) / Double(size))
    }
}

struct TrackerEntry: Identifiable, Hashable, Codable, Sendable {
    let id: String
    var url: String
    var tier: Int
    var status: String
    var peers: Int
    var seeds: Int
    var leechers: Int
    var message: String
}

struct PeerEntry: Identifiable, Hashable, Codable, Sendable {
    let id: String
    var address: String
    var client: String
    var countryCode: String
    var downloadRate: Int64
    var uploadRate: Int64
    var progress: Double
    var flags: String
}

struct SpeedSample: Identifiable, Hashable, Codable, Sendable {
    let id: UUID
    var timestamp: Date
    var downloadRate: Int64
    var uploadRate: Int64

    init(id: UUID = UUID(), timestamp: Date, downloadRate: Int64, uploadRate: Int64) {
        self.id = id
        self.timestamp = timestamp
        self.downloadRate = downloadRate
        self.uploadRate = uploadRate
    }
}

struct TorrentItem: Identifiable, Hashable, Codable, Sendable {
    var id: String // infohash hex (v1 or truncated v2)
    var name: String
    var state: TorrentState
    var progress: Double
    var totalSize: Int64
    var downloadedBytes: Int64
    var uploadedBytes: Int64
    var downloadRate: Int64 // bytes/sec
    var uploadRate: Int64   // bytes/sec
    var seedsConnected: Int
    var seedsTotal: Int
    var peersConnected: Int
    var peersTotal: Int
    var etaSeconds: Int64?  // nil if infinite / not applicable
    var ratio: Double
    var queuePosition: Int
    var savePath: String
    var category: String?
    var tags: [String]
    var dateAdded: Date
    var sequentialDownload: Bool
    var downloadLimitKBps: Int // 0 = unlimited
    var uploadLimitKBps: Int   // 0 = unlimited
    var seedRatioLimit: Double? // nil = use global
    var seedTimeLimitMinutes: Int? // nil = use global
    var errorMessage: String?
    var isSample: Bool
    var pieceCount: Int
    var pieceStates: [UInt8] // 0 = missing, 1 = downloading, 2 = complete
    var files: [TorrentFileEntry]
    var trackers: [TrackerEntry]
    var peers: [PeerEntry]
    var speedHistory: [SpeedSample]
}

struct RSSFeedItem: Identifiable, Hashable, Codable, Sendable {
    var id: UUID = UUID()
    var title: String
    var url: String
    var refreshMinutes: Int = 30
    var enabled: Bool = true
    var lastUpdated: Date?
    var itemCount: Int = 0
}

struct RSSRuleItem: Identifiable, Hashable, Codable, Sendable {
    var id: UUID = UUID()
    var name: String
    var includePattern: String
    var excludePattern: String = ""
    var category: String?
    var savePath: String?
    var enabled: Bool = true
}

struct AlertNotificationItem: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var timestamp: Date
    var title: String
    var detail: String
    var isImportant: Bool = false
}

// MARK: - Formatting Helpers

enum Formatters {
    static func bytes(_ count: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB, .useTB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: max(0, count))
    }

    static func speed(_ bytesPerSec: Int64) -> String {
        guard bytesPerSec > 0 else { return "0 KB/s" }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return "\(formatter.string(fromByteCount: bytesPerSec))/s"
    }

    static func eta(_ seconds: Int64?) -> String {
        guard let seconds, seconds > 0, seconds < 864_000 else { return "—" }
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        let s = seconds % 60
        if h > 0 { return "\(h)h \(m)m" }
        if m > 0 { return "\(m)m \(s)s" }
        return "\(s)s"
    }

    static func ratio(_ value: Double) -> String {
        String(format: "%.2f", value)
    }

    static func percent(_ progress: Double) -> String {
        let pct = max(0, min(1, progress)) * 100
        if pct >= 100 { return "100%" }
        if pct >= 10 { return String(format: "%.1f%%", pct) }
        return String(format: "%.1f%%", pct)
    }
}

// MARK: - Settings

enum EncryptionMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case enabled = "Enabled"
    case forced = "Forced"
    case disabled = "Disabled"
    var id: String { rawValue }
}

enum ProxyKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case none = "None"
    case socks5 = "SOCKS5"
    case socks5Auth = "SOCKS5 (Auth)"
    case http = "HTTP"
    case httpAuth = "HTTP (Auth)"
    var id: String { rawValue }
}

struct AppSettings: Codable, Equatable, Sendable {
    var defaultSavePath: String = (NSHomeDirectory() as NSString).appendingPathComponent("Downloads")
    var moveCompletedPath: String = ""
    var moveOnCompletion: Bool = false
    var launchAtLogin: Bool = false
    var preventSleepWhileActive: Bool = true
    var notifyOnCompletion: Bool = true
    var keepRunningInMenuBar: Bool = true

    // Network
    var listenPort: Int = 51413
    var enableDHT: Bool = true
    var enablePEX: Bool = true
    var enableLPD: Bool = true
    var enableUPnP: Bool = true
    var encryptionMode: EncryptionMode = .enabled

    // Speed & Queue
    var globalDownloadLimitKBps: Int = 0
    var globalUploadLimitKBps: Int = 0
    var altDownloadLimitKBps: Int = 2048
    var altUploadLimitKBps: Int = 512
    var useAltSpeedLimits: Bool = false
    var scheduleAltLimits: Bool = false
    var altScheduleStartHour: Int = 9
    var altScheduleEndHour: Int = 18
    var maxActiveDownloads: Int = 4
    var maxActiveSeeds: Int = 4
    var maxActiveTorrents: Int = 8
    var defaultSeedRatioLimit: Double = 2.0
    var enableSeedRatioLimit: Bool = false
    var defaultSeedTimeMinutes: Int = 1440
    var enableSeedTimeLimit: Bool = false

    // Privacy / Proxy / VPN
    var proxyKind: ProxyKind = .none
    var proxyHost: String = ""
    var proxyPort: Int = 1080
    var proxyUsername: String = ""
    var proxyPassword: String = ""
    var boundInterface: String = "Any"
    var pauseOnInterfaceDrop: Bool = true

    // Watch folder
    var watchFolderEnabled: Bool = false
    var watchFolderPath: String = ""
    var deleteTorrentFromWatchFolder: Bool = false

    // UI Preferences
    var clearGlass: Bool = false
    var focusMode: Bool = false
}

// MARK: - Sample Data (Clearly Labeled)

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
                tags: ["ubuntu", "lts"],
                dateAdded: now.addingTimeInterval(-1420),
                sequentialDownload: false,
                downloadLimitKBps: 0,
                uploadLimitKBps: 0,
                seedRatioLimit: nil,
                seedTimeLimitMinutes: nil,
                errorMessage: nil,
                isSample: true,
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
                    PeerEntry(id: "p1", address: "185.125.190.42:51413", client: "qBittorrent 5.0", countryCode: "GB", downloadRate: 4_200_000, uploadRate: 320_000, progress: 1.0, flags: "d u H E"),
                    PeerEntry(id: "p2", address: "91.189.91.81:6881", client: "Transmission 4.0", countryCode: "DE", downloadRate: 3_150_000, uploadRate: 180_000, progress: 1.0, flags: "d H"),
                    PeerEntry(id: "p3", address: "73.112.44.19:59102", client: "libtorrent 2.0", countryCode: "US", downloadRate: 2_890_000, uploadRate: 510_000, progress: 0.84, flags: "d u X E")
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
                tags: ["debian", "arm64"],
                dateAdded: now.addingTimeInterval(-28_800),
                sequentialDownload: false,
                downloadLimitKBps: 0,
                uploadLimitKBps: 0,
                seedRatioLimit: 4.0,
                seedTimeLimitMinutes: nil,
                errorMessage: nil,
                isSample: true,
                pieceCount: 120,
                pieceStates: Array(repeating: UInt8(2), count: 120),
                files: [
                    TorrentFileEntry(id: 0, path: "debian-12.9.0-arm64-netinst.iso", size: 679_477_248, downloaded: 679_477_248, priority: .normal)
                ],
                trackers: [
                    TrackerEntry(id: "d1", url: "http://bttracker.debian.org:6969/announce", tier: 0, status: "Working", peers: 29, seeds: 192, leechers: 14, message: "Announce OK")
                ],
                peers: [
                    PeerEntry(id: "dp1", address: "141.98.12.7:49210", client: "Deluge 2.1", countryCode: "NL", downloadRate: 0, uploadRate: 1_120_000, progress: 0.42, flags: "u X"),
                    PeerEntry(id: "dp2", address: "104.22.19.88:51413", client: "Grove 0.1", countryCode: "CA", downloadRate: 0, uploadRate: 840_000, progress: 0.71, flags: "u E")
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
                tags: ["fedora"],
                dateAdded: now.addingTimeInterval(-640),
                sequentialDownload: true,
                downloadLimitKBps: 0,
                uploadLimitKBps: 0,
                seedRatioLimit: nil,
                seedTimeLimitMinutes: nil,
                errorMessage: nil,
                isSample: true,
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
                tags: ["cc-by", "4k"],
                dateAdded: now.addingTimeInterval(-86_400),
                sequentialDownload: false,
                downloadLimitKBps: 0,
                uploadLimitKBps: 0,
                seedRatioLimit: nil,
                seedTimeLimitMinutes: nil,
                errorMessage: nil,
                isSample: true,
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
                tags: ["arch"],
                dateAdded: now.addingTimeInterval(-172_800),
                sequentialDownload: false,
                downloadLimitKBps: 0,
                uploadLimitKBps: 0,
                seedRatioLimit: 2.0,
                seedTimeLimitMinutes: nil,
                errorMessage: nil,
                isSample: true,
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

    static func rssFeeds() -> [RSSFeedItem] {
        [
            RSSFeedItem(title: "Ubuntu Releases", url: "https://ubuntu.com/download/desktop/rss", refreshMinutes: 60, enabled: true, lastUpdated: Date().addingTimeInterval(-1800), itemCount: 12),
            RSSFeedItem(title: "Arch Linux ISO Feed", url: "https://archlinux.org/feeds/releases/", refreshMinutes: 120, enabled: true, lastUpdated: Date().addingTimeInterval(-3600), itemCount: 8)
        ]
    }

    static func rssRules() -> [RSSRuleItem] {
        [
            RSSRuleItem(name: "Ubuntu LTS Desktop", includePattern: "ubuntu-.*-desktop-amd64", excludePattern: "beta|rc", category: "Linux ISOs", savePath: nil, enabled: true)
        ]
    }

    static func alerts() -> [AlertNotificationItem] {
        let now = Date()
        return [
            AlertNotificationItem(timestamp: now.addingTimeInterval(-45), title: "Sample shell active", detail: "Displaying labeled sample torrents. Engine connects in Stage 2.", isImportant: true),
            AlertNotificationItem(timestamp: now.addingTimeInterval(-3600), title: "Arch Linux finished seeding", detail: "Target ratio 2.00 reached.", isImportant: false)
        ]
    }
}
