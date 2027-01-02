import AppKit
import SwiftUI

@MainActor
final class GroveAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Notifier.shared.setUp()
        Notifier.shared.onAction = { action, id in
            let store = TorrentStore.shared
            switch action {
            case .show: store.showInFinder([id])
            case .keepSharing: store.setSeedRule(.keep, for: [id])
            }
        }
        #if DEBUG
        if let name = ProcessInfo.processInfo.environment["GROVE_APPEARANCE"] {
            NSApp.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua)
        }
        if let screen = ProcessInfo.processInfo.environment["GROVE_SHOW"] {
            Task {
                try? await Task.sleep(for: .milliseconds(700))
                Self.show(screen)
            }
        }
        #endif
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(windowClosed), name: NSWindow.willCloseNotification, object: nil)
        center.addObserver(self, selector: #selector(windowOpened), name: NSWindow.didBecomeMainNotification, object: nil)
    }

    #if DEBUG
    /// Opens one screen directly, to review it without touching the keyboard.
    private static func show(_ screen: String) {
        let store = TorrentStore.shared
        switch screen {
        case "settings":
            if let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: 0, context: nil,
                                            characters: ",", charactersIgnoringModifiers: ",", isARepeat: false, keyCode: 43) {
                _ = NSApp.mainMenu?.performKeyEquivalent(with: event)
            }
        case "add": store.openAddSheet(source: ProcessInfo.processInfo.environment["GROVE_SOURCE"] ?? "")
        case "narrow": NSApp.windows.first { $0.canBecomeMain }?.setContentSize(NSSize(width: 720, height: 440))
        case "wide": NSApp.windows.first { $0.canBecomeMain }?.setContentSize(NSSize(width: 1120, height: 628))
        case "mid": NSApp.windows.first { $0.canBecomeMain }?.setContentSize(NSSize(width: 900, height: 560))
        case "shrink", "grow":
            Task {
                let window = NSApp.windows.first { $0.canBecomeMain }
                let down = stride(from: 1120.0, through: 740, by: -20), up = stride(from: 740.0, through: 1120, by: 20)
                for width in Array(down) + (screen == "grow" ? Array(up) : []) {
                    window?.setContentSize(NSSize(width: width, height: 600))
                    try? await Task.sleep(for: .milliseconds(15))
                }
            }
        case "create": store.showCreateSheet = true
        case "files": store.awaitingFileSelectionID = store.torrents.first?.id
        case "trash": store.askToTrash(store.selection)
        case "activity":
            store.report(String(localized: "Download finished"), "debian-12.9.0-arm64-netinst.iso")
            store.report(String(localized: "VPN disconnected"), "utun4", problem: true)
            store.sidebar = .activity
        default: break
        }
    }
    #endif

    // The Dock icon goes away with the last window while Grove stays in the menu bar.
    @objc private func windowClosed(_ notification: Notification) {
        Task {
            try? await Task.sleep(for: .milliseconds(100))
            guard TorrentStore.shared.settings.keepRunningInMenuBar else { return }
            let hasWindow = NSApp.windows.contains { ($0.isVisible || $0.isMiniaturized) && $0.canBecomeMain }
            if !hasWindow { NSApp.setActivationPolicy(.accessory) }
        }
    }

    @objc private func windowOpened(_ notification: Notification) {
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !TorrentStore.shared.settings.keepRunningInMenuBar
    }

    func applicationWillTerminate(_ notification: Notification) {
        TorrentStore.shared.shutdown()
    }
}

@main
struct GroveApp: App {
    @NSApplicationDelegateAdaptor(GroveAppDelegate.self) private var appDelegate
    @State private var store = TorrentStore.shared

    var body: some Scene {
        Window("Grove", id: "main") {
            MainView()
                .environment(\.torrentStore, store)
                .frame(minWidth: 740, minHeight: 440)
                .onOpenURL { store.handleExternalURL($0) }
        }
        .defaultSize(width: 1120, height: 680)
        .commands { GroveCommands(store: store) }

        Settings {
            SettingsView().environment(\.torrentStore, store)
        }

        MenuBarExtra(isInserted: $store.showsMenuBarIcon) {
            MenuBarView().environment(\.torrentStore, store)
        } label: {
            Image(nsImage: Self.menuBarIcon).accessibilityLabel("Grove")
        }
        .menuBarExtraStyle(.window)
    }

    private static let menuBarIcon: NSImage = {
        let image = NSImage(named: "MenuBarIcon") ?? NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: nil) ?? NSImage()
        image.isTemplate = true
        return image
    }()
}

/// Nothing here may read the store: that would make every change re-evaluate the whole
/// scene, nested once per window. The views below read it, and only they refresh.
struct GroveCommands: Commands {
    let store: TorrentStore

    var body: some Commands {
        CommandGroup(replacing: .newItem) { FileMenu(store: store) }
        CommandGroup(after: .textEditing) { FindButton(store: store) }
        CommandGroup(before: .sidebar) { SortMenu(store: store) }
        SidebarCommands()
        InspectorCommands()
        CommandMenu("Transfer") { TransferMenu(store: store) }
    }
}

private struct FileMenu: View {
    let store: TorrentStore

    var body: some View {
        Button("Add Torrent…") { store.openAddSheet() }.keyboardShortcut("n")
        Button("Create Torrent…") { store.showCreateSheet = true }.keyboardShortcut("n", modifiers: [.command, .shift])
        Divider()
        Button("Show in Finder") { store.showInFinder(store.selection) }
            .keyboardShortcut("r")
            .disabled(store.selection.isEmpty)
    }
}

private struct FindButton: View {
    let store: TorrentStore

    var body: some View {
        Button("Find") {
            if store.sidebar == .activity { store.sidebar = .all }
            store.isSearching = true
        }
        .keyboardShortcut("f")
    }
}

private struct TransferMenu: View {
    let store: TorrentStore

    var body: some View {
        TransferActions(ids: store.selection, inMenuBar: true).environment(\.torrentStore, store)
        Divider()
        Button("Pause All") { store.pauseAll() }
        Button("Resume All") { store.resumeAll() }
        Toggle("Slow Mode", isOn: Binding(get: { store.settings.useAltSpeedLimits }, set: { store.settings.useAltSpeedLimits = $0 }))
            .disabled(store.settings.scheduleAltLimits)
    }
}

enum SortKey: Hashable { case queue, name, speed, timeLeft, size, added, other }

struct SortMenu: View {
    let store: TorrentStore

    var body: some View {
        Picker("Sort By", selection: sortKey) {
            Text("Queue").tag(SortKey.queue)
            Text("Name").tag(SortKey.name)
            Text("Speed").tag(SortKey.speed)
            Text("Time Left").tag(SortKey.timeLeft)
            Text("Size").tag(SortKey.size)
            Text("Date Added").tag(SortKey.added)
        }
        Divider()
    }

    private var sortKey: Binding<SortKey> {
        Binding(
            get: {
                guard let path = store.sortOrder.first?.keyPath else { return .queue }
                if path == \TorrentItem.name { return .name }
                if path == \TorrentItem.mainRate { return .speed }
                if path == \TorrentItem.etaSortKey { return .timeLeft }
                if path == \TorrentItem.totalSize { return .size }
                if path == \TorrentItem.dateAdded { return .added }
                return .other
            },
            set: { key in
                switch key {
                case .queue, .other: store.sortOrder = []
                case .name: store.sortOrder = [KeyPathComparator(\.name)]
                case .speed: store.sortOrder = [KeyPathComparator(\.mainRate, order: .reverse)]
                case .timeLeft: store.sortOrder = [KeyPathComparator(\.etaSortKey)]
                case .size: store.sortOrder = [KeyPathComparator(\.totalSize, order: .reverse)]
                case .added: store.sortOrder = [KeyPathComparator(\.dateAdded, order: .reverse)]
                }
            }
        )
    }
}
