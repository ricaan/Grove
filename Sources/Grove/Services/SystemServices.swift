import Foundation
import IOKit.pwr_mgt
import ServiceManagement
import Darwin

// MARK: - Persistent Sidecar Store

struct GroveMetadata: Codable {
    var settings = AppSettings()
    var torrentCategories: [String: String] = [:]
    /// Sharing rules the user set for one torrent. Anything missing follows the general rule.
    var seedRules: [String: SeedRule] = [:]
    /// Torrents whose completion was already announced (and moved, if asked).
    var completed: Set<String> = []
    /// False until torrents that were sharing before this version are marked to keep sharing.
    var seedRulesMigrated = false
    var seenWatchFiles: [String] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        settings = try c.decodeIfPresent(AppSettings.self, forKey: .settings) ?? AppSettings()
        torrentCategories = try c.decodeIfPresent([String: String].self, forKey: .torrentCategories) ?? [:]
        seedRules = try c.decodeIfPresent([String: SeedRule].self, forKey: .seedRules) ?? [:]
        completed = try c.decodeIfPresent(Set<String>.self, forKey: .completed) ?? []
        seedRulesMigrated = try c.decodeIfPresent(Bool.self, forKey: .seedRulesMigrated) ?? false
        seenWatchFiles = try c.decodeIfPresent([String].self, forKey: .seenWatchFiles) ?? []
    }
}

enum GrovePaths {
    static var appSupportDir: URL {
        #if DEBUG
        // Lets tests and reviews run without touching the real library.
        if let custom = ProcessInfo.processInfo.environment["GROVE_STATE_DIR"] {
            let dir = URL(fileURLWithPath: custom, isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir
        }
        #endif
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("Grove", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var metadataURL: URL {
        appSupportDir.appendingPathComponent("metadata.json")
    }

    static func loadMetadata() -> GroveMetadata {
        guard let data = try? Data(contentsOf: metadataURL) else { return GroveMetadata() }
        do {
            return try JSONDecoder().decode(GroveMetadata.self, from: data)
        } catch {
            // Keep the unreadable file instead of overwriting it with defaults.
            let backup = metadataURL.deletingPathExtension().appendingPathExtension("damaged.json")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.copyItem(at: metadataURL, to: backup)
            GroveLog.error("metadata.json could not be read; a copy was kept")
            return GroveMetadata()
        }
    }

    static func saveMetadata(_ meta: GroveMetadata) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(meta) {
            try? data.write(to: metadataURL, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: metadataURL.path)
        }
    }
}

// MARK: - Sleep Prevention (IOPMAssertion)

final class SleepAssertionController {
    private var assertionID: IOPMAssertionID = 0
    private var isActive = false

    func update(shouldPreventSleep: Bool) {
        if shouldPreventSleep && !isActive {
            let reason = "Grove is transferring active torrents" as CFString
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                reason,
                &assertionID
            )
            isActive = (result == kIOReturnSuccess)
        } else if !shouldPreventSleep && isActive {
            IOPMAssertionRelease(assertionID)
            assertionID = 0
            isActive = false
        }
    }

    deinit {
        if isActive {
            IOPMAssertionRelease(assertionID)
        }
    }
}

// MARK: - Network Interface Inspector (VPN kill-switch support)

enum NetworkInterfaces {
    static func activeNames() -> [String] {
        var result = Set<String>()
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return [] }
        defer { freeifaddrs(ifaddr) }

        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let current = ptr {
            let flags = Int32(current.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isRunning = (flags & IFF_RUNNING) != 0
            if isUp && isRunning, let cName = current.pointee.ifa_name {
                let name = String(cString: cName)
                if !name.hasPrefix("lo") {
                    result.insert(name)
                }
            }
            ptr = current.pointee.ifa_next
        }
        return Array(result).sorted()
    }

    static func isInterfaceUp(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == AppSettings.anyInterface { return true }
        return activeNames().contains(trimmed)
    }
}

// MARK: - Launch at Login (SMAppService)

enum LaunchAtLoginManager {
    static func setEnabled(_ enabled: Bool) {
        guard #available(macOS 13.0, *) else { return }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Silently ignore when running from an unsigned CLI build
        }
    }
}
