import Foundation
import IOKit.pwr_mgt
import ServiceManagement
import UserNotifications
import Darwin

// MARK: - Persistent Sidecar Store

struct GroveMetadataSidecar: Codable {
    var settings: AppSettings = AppSettings()
    var torrentCategories: [String: String] = [:]
    var torrentTags: [String: [String]] = [:]
    var rssFeeds: [RSSFeedItem] = []
    var rssRules: [RSSRuleItem] = []
    var seenWatchFiles: [String] = []
}

enum GrovePaths {
    static var appSupportDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("Grove", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var metadataURL: URL {
        appSupportDir.appendingPathComponent("metadata.json")
    }

    static func loadMetadata() -> GroveMetadataSidecar {
        guard let data = try? Data(contentsOf: metadataURL),
              let decoded = try? JSONDecoder().decode(GroveMetadataSidecar.self, from: data) else {
            return GroveMetadataSidecar()
        }
        return decoded
    }

    static func saveMetadata(_ meta: GroveMetadataSidecar) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(meta) {
            try? data.write(to: metadataURL, options: .atomic)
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
        if trimmed.isEmpty || trimmed == "Any" { return true }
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

// MARK: - User Notifications

enum NotificationHelper {
    static func requestPermissionIfPossible() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func notify(title: String, body: String) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
