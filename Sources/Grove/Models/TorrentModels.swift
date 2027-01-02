import Foundation

// MARK: - Navigation & Filters

enum SidebarItem: Hashable, Identifiable, Sendable {
    case all, downloading, sharing, done, paused
    case category(String)
    case activity

    static let transfers: [SidebarItem] = [.all, .downloading, .sharing, .done, .paused]

    var id: Self { self }

    var title: String {
        switch self {
        case .all: return String(localized: "All")
        case .downloading: return String(localized: "Downloading")
        case .sharing: return String(localized: "Sharing")
        case .done: return String(localized: "sidebar.done", defaultValue: "Done")
        case .paused: return String(localized: "Paused")
        case .category(let name): return name
        case .activity: return String(localized: "Activity")
        }
    }

    var systemImage: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .downloading: return "arrow.down.circle"
        case .sharing: return "arrow.up.circle"
        case .done: return "checkmark.circle"
        case .paused: return "pause.circle"
        case .category: return "folder"
        case .activity: return "clock.arrow.circlepath"
        }
    }

    func includes(_ item: TorrentItem) -> Bool {
        switch self {
        case .all: return true
        case .downloading:
            return !item.isFinished && [.downloading, .fetchingMetadata, .queued, .checking].contains(item.state)
        case .sharing: return item.state == .seeding || (item.isFinished && item.state == .queued)
        case .done: return item.isFinished
        case .paused: return item.state == .paused
        case .category(let name): return item.category == name
        case .activity: return false
        }
    }
}

// MARK: - Torrent State & Priorities

enum TorrentState: String, Codable, Sendable {
    case downloading, seeding, completed, paused, checking, fetchingMetadata, queued, error

    var label: String {
        switch self {
        case .downloading: return String(localized: "Downloading")
        case .seeding: return String(localized: "Sharing")
        case .completed: return String(localized: "Done")
        case .paused: return String(localized: "Paused")
        case .checking: return String(localized: "Checking files")
        case .fetchingMetadata: return String(localized: "Getting details")
        case .queued: return String(localized: "Waiting")
        case .error: return String(localized: "Error")
        }
    }

    var systemImage: String {
        switch self {
        case .downloading: return "arrow.down"
        case .seeding: return "arrow.up"
        case .completed: return "checkmark"
        case .paused: return "pause"
        case .checking: return "magnifyingglass"
        case .fetchingMetadata: return "ellipsis"
        case .queued: return "clock"
        case .error: return "exclamationmark.triangle"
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
        case .skip: return String(localized: "Skip")
        case .low: return String(localized: "Low")
        case .normal: return String(localized: "Normal")
        case .high: return String(localized: "High")
        }
    }

    /// libtorrent uses 0...7. Anything between our steps counts as Normal.
    init(engineValue: Int) { self = FilePriority(rawValue: engineValue) ?? .normal }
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
    var dateAdded: Date
    var sequentialDownload: Bool
    var downloadLimitKBps: Int // 0 = unlimited
    var uploadLimitKBps: Int   // 0 = unlimited
    var isFinished: Bool       // every selected file is on disk
    var everDownloaded: Int64  // bytes ever received, 0 for torrents created here
    var seedingSeconds: Int64
    var errorMessage: String?
    var pieceCount: Int
    var pieceStates: [UInt8] // 0 = missing, 1 = downloading, 2 = complete
    var files: [TorrentFileEntry]
    var trackers: [TrackerEntry]
    var peers: [PeerEntry]
    var speedHistory: [SpeedSample]
}

extension TorrentItem {
    var isActive: Bool { [.downloading, .seeding, .checking, .fetchingMetadata].contains(state) }
    var isPaused: Bool { state == .paused || state == .completed }
    /// Every file is set to Skip, so nothing will download until the user picks some.
    var needsFileSelection: Bool { !files.isEmpty && files.allSatisfy { $0.priority == .skip } }
    /// What the speed column shows: upload while sharing, download otherwise.
    var mainRate: Int64 { state == .seeding ? uploadRate : downloadRate }
    var etaSortKey: Int64 { etaSeconds ?? .max }
}

struct ActivityItem: Identifiable, Hashable, Sendable {
    var id = UUID()
    var timestamp = Date()
    var title: String
    var detail: String
    var isProblem = false
    var isRead = false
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
        return Duration.seconds(seconds).formatted(.units(allowed: [.days, .hours, .minutes, .seconds], width: .narrow, maximumUnitCount: 2))
    }

    static func ratio(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(2)))
    }

    /// Rounds down, so 99.9% never reads as finished.
    static func percent(_ progress: Double) -> String {
        max(0, min(1, progress)).formatted(.percent.precision(.fractionLength(0)).rounded(rule: .down))
    }
}
