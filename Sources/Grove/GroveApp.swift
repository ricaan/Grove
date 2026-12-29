import SwiftUI
import AppKit

final class GroveAppDelegate: NSObject, NSApplicationDelegate {
    var onOpenURLs: (([URL]) -> Void)?
    var onWillTerminate: (() -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Show Dock icon while main window is open
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.updateDockPolicyAfterWindowChange()
        }
        NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: nil,
            queue: .main
        ) { _ in
            if NSApp.activationPolicy() != .regular {
                NSApp.setActivationPolicy(.regular)
            }
        }
    }

    private func updateDockPolicyAfterWindowChange() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            let hasVisibleMainWindow = NSApp.windows.contains { win in
                win.isVisible && win.className != "NSStatusBarWindow" && win.frame.width > 320
            }
            NSApp.setActivationPolicy(hasVisibleMainWindow ? .regular : .accessory)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep running in menu bar when window closes
        return false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        NSApp.setActivationPolicy(.regular)
        onOpenURLs?(urls)
    }

    func applicationWillTerminate(_ notification: Notification) {
        onWillTerminate?()
    }
}

@main
struct GroveApp: App {
    @NSApplicationDelegateAdaptor(GroveAppDelegate.self) private var appDelegate
    @State private var store = TorrentStore()

    var body: some Scene {
        Window("Grove", id: "main") {
            MainShellView()
                .environment(store)
                .frame(minWidth: 900, minHeight: 580)
                .onAppear {
                    appDelegate.onOpenURLs = { urls in
                        Task { @MainActor in
                            for url in urls {
                                store.handleExternalURL(url)
                            }
                        }
                    }
                    appDelegate.onWillTerminate = {
                        Task { @MainActor in
                            store.shutdown()
                        }
                    }
                }
                .onOpenURL { url in
                    store.handleExternalURL(url)
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 740)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Add Torrent or Magnet…") {
                    store.openAddSheet()
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("Create .torrent File…") {
                    store.showCreateTorrentSheet = true
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }

            CommandMenu("Grove") {
                Button("Command Palette…") {
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) {
                        store.showCommandPalette.toggle()
                    }
                }
                .keyboardShortcut("k", modifiers: .command)

                Divider()

                Button("Pause All") { store.pauseAll() }
                Button("Resume All") { store.resumeAll() }
                Button(store.settings.useAltSpeedLimits ? "Disable Alt Speed Limits" : "Enable Alt Speed Limits") {
                    store.toggleAltSpeedLimits()
                }

                Divider()

                Button("Settings…") {
                    store.showSettingsSheet = true
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }

        MenuBarExtra {
            MenuBarPopoverView()
                .environment(store)
        } label: {
            Image(systemName: "arrow.down.circle.dotted")
                .symbolRenderingMode(.hierarchical)
        }
        .menuBarExtraStyle(.window)
    }
}
