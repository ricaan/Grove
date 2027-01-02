import Foundation

/// What Grove does once a download finishes.
enum SeedAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case stop, ratio, time, keep

    var id: String { rawValue }

    var title: String {
        switch self {
        case .stop: return String(localized: "Stop sharing")
        case .ratio: return String(localized: "Share until a ratio")
        case .time: return String(localized: "Share for a time")
        case .keep: return String(localized: "Keep sharing")
        }
    }
}

struct SeedRule: Codable, Equatable, Sendable {
    var action: SeedAction
    var ratio: Double = 2.0
    var minutes: Int = 1440

    static let keep = SeedRule(action: .keep)

    /// - Parameter isExplicit: the user chose this rule for this torrent, rather than
    ///   inheriting the general one. Torrents made on this Mac never downloaded anything,
    ///   so the general rule leaves them alone: they exist to be shared.
    func shouldStop(_ item: TorrentItem, isExplicit: Bool) -> Bool {
        guard item.isFinished else { return false }
        guard isExplicit || item.everDownloaded > 0 else { return false }
        switch action {
        case .keep: return false
        case .stop: return true
        case .time: return item.seedingSeconds >= Int64(minutes) * 60
        case .ratio:
            let base = item.everDownloaded > 0 ? item.everDownloaded : item.totalSize
            guard base > 0 else { return false }
            return Double(item.uploadedBytes) / Double(base) >= ratio
        }
    }

    var summary: String {
        switch action {
        case .stop: return String(localized: "stopping")
        case .keep: return String(localized: "until you stop it")
        case .ratio: return String(localized: "until ratio \(Formatters.ratio(ratio))")
        case .time:
            let time = Duration.seconds(minutes * 60).formatted(.units(allowed: [.days, .hours, .minutes], width: .wide))
            return String(localized: "for \(time)")
        }
    }
}
