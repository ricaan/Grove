import Foundation

enum EncryptionMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case enabled = "Enabled"
    case forced = "Forced"
    case disabled = "Disabled"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .enabled: return String(localized: "Preferred")
        case .forced: return String(localized: "Required")
        case .disabled: return String(localized: "Off")
        }
    }
}

enum ProxyKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case none = "None"
    case socks5 = "SOCKS5"
    case socks5Auth = "SOCKS5 (Auth)"
    case http = "HTTP"
    case httpAuth = "HTTP (Auth)"
    var id: String { rawValue }

    var needsPassword: Bool { self == .socks5Auth || self == .httpAuth }

    var title: String {
        switch self {
        case .none: return String(localized: "None")
        case .socks5: return "SOCKS5"
        case .socks5Auth: return String(localized: "SOCKS5 with password")
        case .http: return "HTTP"
        case .httpAuth: return String(localized: "HTTP with password")
        }
    }
}

struct AppSettings: Codable, Equatable, Sendable {
    static let anyInterface = "Any"

    var defaultSavePath = (NSHomeDirectory() as NSString).appendingPathComponent("Downloads")
    var moveCompletedPath = ""
    var moveOnCompletion = false
    var launchAtLogin = false
    var preventSleepWhileActive = true
    var notifyOnCompletion = true
    var keepRunningInMenuBar = true

    // Sharing
    var seedAction = SeedAction.stop
    var defaultSeedRatioLimit = 2.0
    var defaultSeedTimeMinutes = 1440

    // Network
    var listenPort = 51413
    var enableDHT = true
    var enablePEX = true
    var enableLPD = true
    var enableUPnP = true
    var encryptionMode = EncryptionMode.enabled

    // Speed and queue
    var globalDownloadLimitKBps = 0
    var globalUploadLimitKBps = 0
    var altDownloadLimitKBps = 2048
    var altUploadLimitKBps = 512
    var useAltSpeedLimits = false
    var scheduleAltLimits = false
    var altScheduleStartHour = 9
    var altScheduleEndHour = 18
    var maxActiveDownloads = 4
    var maxActiveSeeds = 4
    var maxActiveTorrents = 8

    // Privacy
    var proxyKind = ProxyKind.none
    var proxyHost = ""
    var proxyPort = 1080
    var proxyUsername = ""
    var boundInterface = AppSettings.anyInterface
    var pauseOnInterfaceDrop = true

    // Watched folder
    var watchFolderEnabled = false
    var watchFolderPath = ""
    var deleteTorrentFromWatchFolder = false

    /// Password found in a settings file written by Grove 0.1. It moves to the Keychain on
    /// first launch and is written back only if the Keychain refused it, so it is never lost.
    var legacyProxyPassword: String?

    var generalSeedRule: SeedRule {
        SeedRule(action: seedAction, ratio: defaultSeedRatioLimit, minutes: defaultSeedTimeMinutes)
    }

    init() {}
}

// Every key is optional when reading. Otherwise adding one setting would make an older file
// unreadable and reset everything, categories included.
extension AppSettings {
    enum CodingKeys: String, CodingKey {
        case defaultSavePath, moveCompletedPath, moveOnCompletion, launchAtLogin, preventSleepWhileActive
        case notifyOnCompletion, keepRunningInMenuBar
        case seedAction, defaultSeedRatioLimit, defaultSeedTimeMinutes
        case listenPort, enableDHT, enablePEX, enableLPD, enableUPnP, encryptionMode
        case globalDownloadLimitKBps, globalUploadLimitKBps, altDownloadLimitKBps, altUploadLimitKBps
        case useAltSpeedLimits, scheduleAltLimits, altScheduleStartHour, altScheduleEndHour
        case maxActiveDownloads, maxActiveSeeds, maxActiveTorrents
        case proxyKind, proxyHost, proxyPort, proxyUsername, boundInterface, pauseOnInterfaceDrop
        case watchFolderEnabled, watchFolderPath, deleteTorrentFromWatchFolder
        case legacyProxyPassword = "proxyPassword"
    }

    private enum LegacyKeys: String, CodingKey { case enableSeedRatioLimit, enableSeedTimeLimit }

    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ path: WritableKeyPath<AppSettings, T>) {
            if let value = (try? c.decodeIfPresent(T.self, forKey: key)) ?? nil { self[keyPath: path] = value }
        }
        read(.defaultSavePath, \.defaultSavePath)
        read(.moveCompletedPath, \.moveCompletedPath)
        read(.moveOnCompletion, \.moveOnCompletion)
        read(.launchAtLogin, \.launchAtLogin)
        read(.preventSleepWhileActive, \.preventSleepWhileActive)
        read(.notifyOnCompletion, \.notifyOnCompletion)
        read(.keepRunningInMenuBar, \.keepRunningInMenuBar)
        read(.defaultSeedRatioLimit, \.defaultSeedRatioLimit)
        read(.defaultSeedTimeMinutes, \.defaultSeedTimeMinutes)
        read(.listenPort, \.listenPort)
        read(.enableDHT, \.enableDHT)
        read(.enablePEX, \.enablePEX)
        read(.enableLPD, \.enableLPD)
        read(.enableUPnP, \.enableUPnP)
        read(.encryptionMode, \.encryptionMode)
        read(.globalDownloadLimitKBps, \.globalDownloadLimitKBps)
        read(.globalUploadLimitKBps, \.globalUploadLimitKBps)
        read(.altDownloadLimitKBps, \.altDownloadLimitKBps)
        read(.altUploadLimitKBps, \.altUploadLimitKBps)
        read(.useAltSpeedLimits, \.useAltSpeedLimits)
        read(.scheduleAltLimits, \.scheduleAltLimits)
        read(.altScheduleStartHour, \.altScheduleStartHour)
        read(.altScheduleEndHour, \.altScheduleEndHour)
        read(.maxActiveDownloads, \.maxActiveDownloads)
        read(.maxActiveSeeds, \.maxActiveSeeds)
        read(.maxActiveTorrents, \.maxActiveTorrents)
        read(.proxyKind, \.proxyKind)
        read(.proxyHost, \.proxyHost)
        read(.proxyPort, \.proxyPort)
        read(.proxyUsername, \.proxyUsername)
        read(.boundInterface, \.boundInterface)
        read(.pauseOnInterfaceDrop, \.pauseOnInterfaceDrop)
        read(.watchFolderEnabled, \.watchFolderEnabled)
        read(.watchFolderPath, \.watchFolderPath)
        read(.deleteTorrentFromWatchFolder, \.deleteTorrentFromWatchFolder)

        if let password = try? c.decodeIfPresent(String.self, forKey: .legacyProxyPassword), !password.isEmpty {
            legacyProxyPassword = password
        }
        if c.contains(.seedAction) {
            read(.seedAction, \.seedAction)
        } else {
            // Grove 0.1 had two switches that were never applied. Honor what the user picked.
            let old = try decoder.container(keyedBy: LegacyKeys.self)
            if (try? old.decodeIfPresent(Bool.self, forKey: .enableSeedRatioLimit)) == true {
                seedAction = .ratio
            } else if (try? old.decodeIfPresent(Bool.self, forKey: .enableSeedTimeLimit)) == true {
                seedAction = .time
            }
        }
    }
}
