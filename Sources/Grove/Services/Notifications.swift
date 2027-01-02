import Foundation
import UserNotifications

/// Download notifications, with "Show in Finder" and "Keep Sharing" actions.
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    enum Action: String { case show, keepSharing }

    static let shared = Notifier()
    var onAction: (@MainActor (Action, String) -> Void)?

    // UNUserNotificationCenter traps when the process is not a real app bundle.
    private var center: UNUserNotificationCenter? {
        Bundle.main.bundleURL.pathExtension == "app" ? .current() : nil
    }

    func setUp() {
        guard let center else { return }
        center.delegate = self
        let show = UNNotificationAction(identifier: Action.show.rawValue, title: String(localized: "Show in Finder"), options: .foreground)
        let keep = UNNotificationAction(identifier: Action.keepSharing.rawValue, title: String(localized: "Keep Sharing"))
        center.setNotificationCategories([
            UNNotificationCategory(identifier: "stopped", actions: [show, keep], intentIdentifiers: []),
            UNNotificationCategory(identifier: "finished", actions: [show], intentIdentifiers: [])
        ])
    }

    /// Asked when the first torrent is added, which is when it starts to make sense.
    func requestPermission() {
        center?.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func post(title: String, body: String, torrentID: String? = nil, stopped: Bool = false) {
        guard let center else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if let torrentID {
            content.userInfo = ["id": torrentID]
            content.categoryIdentifier = stopped ? "stopped" : "finished"
        }
        center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let id = response.notification.request.content.userInfo["id"] as? String else { return }
        let action = Action(rawValue: response.actionIdentifier) ?? .show
        await MainActor.run { onAction?(action, id) }
    }
}
