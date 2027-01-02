import SwiftUI

struct SettingsView: View {
    @AppStorage("settingsTab") private var tab = "general"

    var body: some View {
        TabView(selection: $tab) {
            GeneralPane().tabItem { Label("General", systemImage: "gearshape") }.tag("general")
            SharingPane().tabItem { Label(String(localized: "settings.sharing", defaultValue: "Sharing"), systemImage: "arrow.up.circle") }.tag("sharing")
            SpeedPane().tabItem { Label("Speed", systemImage: "speedometer") }.tag("speed")
            NetworkPane().tabItem { Label("Network", systemImage: "network") }.tag("network")
            PrivacyPane().tabItem { Label("Privacy", systemImage: "lock.shield") }.tag("privacy")
            FoldersPane().tabItem { Label("Folders", systemImage: "folder.badge.gearshape") }.tag("folders")
        }
        .frame(width: 540)
    }
}

private struct Pane<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Form { content }
            .formStyle(.grouped)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct Note: View {
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }
    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(GroveColor.textSecondary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct GeneralPane: View {
    @Environment(\.torrentStore) private var store

    var body: some View {
        @Bindable var store = store
        Pane {
            Section {
                Toggle("Open Grove at login", isOn: $store.settings.launchAtLogin)
                Toggle("Show in the menu bar", isOn: $store.settings.keepRunningInMenuBar)
            } footer: {
                Note("With the menu bar icon, downloads continue after you close the window. Without it, closing the window quits Grove.")
            }
            Section {
                Toggle("Notify when a download finishes", isOn: $store.settings.notifyOnCompletion)
                Toggle("Keep the Mac awake during transfers", isOn: $store.settings.preventSleepWhileActive)
            }
        }
    }
}

private struct SharingPane: View {
    @Environment(\.torrentStore) private var store

    var body: some View {
        @Bindable var store = store
        Pane {
            Section {
                Picker("When a download finishes", selection: $store.settings.seedAction) {
                    ForEach(SeedAction.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.radioGroup)
                if store.settings.seedAction == .ratio { RatioField(ratio: $store.settings.defaultSeedRatioLimit) }
                if store.settings.seedAction == .time { HoursField(minutes: $store.settings.defaultSeedTimeMinutes) }
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Note(explanation)
                    Note("While downloading, BitTorrent also uploads parts of the file. This setting applies at 100%. You can change it for a single torrent in the inspector.")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var explanation: LocalizedStringKey {
        switch store.settings.seedAction {
        case .stop: return "The files stay on your Mac and Grove stops uploading them."
        case .ratio: return "A ratio of 2 means uploading twice what you downloaded."
        case .time: return "Only the time spent sharing counts."
        case .keep: return "Grove keeps uploading until you stop it."
        }
    }
}

private struct LimitField: View {
    let title: LocalizedStringKey
    @Binding var value: Int

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                TextField(title, value: Binding(get: { value }, set: { value = min(max($0, 0), 10_000_000) }), format: .number, prompt: Text(verbatim: "0"))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
                Text(verbatim: "KB/s").foregroundStyle(GroveColor.textSecondary)
            }
        }
    }
}

private struct SpeedPane: View {
    @Environment(\.torrentStore) private var store

    var body: some View {
        @Bindable var store = store
        Pane {
            Section {
                LimitField(title: "Download limit", value: $store.settings.globalDownloadLimitKBps)
                LimitField(title: "Upload limit", value: $store.settings.globalUploadLimitKBps)
            } footer: { Note("0 means no limit.") }
            Section("Slow mode") {
                Toggle("Use slow mode now", isOn: $store.settings.useAltSpeedLimits)
                    .disabled(store.settings.scheduleAltLimits)
                LimitField(title: "Download limit", value: $store.settings.altDownloadLimitKBps)
                LimitField(title: "Upload limit", value: $store.settings.altUploadLimitKBps)
                Toggle("Turn on by schedule", isOn: $store.settings.scheduleAltLimits)
                if store.settings.scheduleAltLimits {
                    hour("From", $store.settings.altScheduleStartHour)
                    hour("To", $store.settings.altScheduleEndHour)
                }
            }
            Section("At the same time") {
                Stepper("Downloads: \(store.settings.maxActiveDownloads)", value: $store.settings.maxActiveDownloads, in: 1...50)
                Stepper("Sharing: \(store.settings.maxActiveSeeds)", value: $store.settings.maxActiveSeeds, in: 1...50)
                Stepper("Total: \(store.settings.maxActiveTorrents)", value: $store.settings.maxActiveTorrents, in: 1...100)
            }
        }
    }

    private func hour(_ title: LocalizedStringKey, _ value: Binding<Int>) -> some View {
        Picker(title, selection: value) {
            ForEach(0..<24, id: \.self) { hour in
                Text(Calendar.current.date(from: DateComponents(hour: hour)) ?? .now, format: .dateTime.hour().minute()).tag(hour)
            }
        }
    }
}

private struct NetworkPane: View {
    @Environment(\.torrentStore) private var store

    var body: some View {
        @Bindable var store = store
        Pane {
            Section {
                TextField("Port", value: Binding(
                    get: { store.settings.listenPort },
                    set: { store.settings.listenPort = min(max($0, 1024), 65535) }
                ), format: .number.grouping(.never))
                Toggle("Open the port on the router (UPnP)", isOn: $store.settings.enableUPnP)
            }
            Section("Find more peers") {
                Toggle("Without a tracker (DHT)", isOn: $store.settings.enableDHT)
                Toggle("Through other peers (PEX)", isOn: $store.settings.enablePEX)
                Toggle("On your local network", isOn: $store.settings.enableLPD)
            }
            Section {
                Picker("Encryption", selection: $store.settings.encryptionMode) {
                    ForEach(EncryptionMode.allCases) { Text($0.title).tag($0) }
                }
            }
        }
    }
}

private struct PrivacyPane: View {
    @Environment(\.torrentStore) private var store

    private var interfaces: [String] {
        var names = [AppSettings.anyInterface] + store.availableInterfaces
        if !names.contains(store.settings.boundInterface) { names.append(store.settings.boundInterface) }
        return names
    }

    var body: some View {
        @Bindable var store = store
        Pane {
            Section("VPN") {
                Picker("Use only this connection", selection: $store.settings.boundInterface) {
                    ForEach(interfaces, id: \.self) { name in
                        if name == AppSettings.anyInterface { Text("Any").tag(name) } else { Text(name).tag(name) }
                    }
                }
                Toggle("Stop all traffic if it disconnects", isOn: $store.settings.pauseOnInterfaceDrop)
                    .disabled(store.settings.boundInterface == AppSettings.anyInterface)
                Note("VPN connections usually start with “utun”.")
            }
            Section("Proxy") {
                Picker("Type", selection: $store.settings.proxyKind) {
                    ForEach(ProxyKind.allCases) { Text($0.title).tag($0) }
                }
                if store.settings.proxyKind != .none {
                    CommitField(title: "Server", value: store.settings.proxyHost) { store.settings.proxyHost = $0 }
                    TextField("Port", value: Binding(
                        get: { store.settings.proxyPort },
                        set: { store.settings.proxyPort = min(max($0, 1), 65535) }
                    ), format: .number.grouping(.never))
                }
                if store.settings.proxyKind.needsPassword {
                    CommitField(title: "User", value: store.settings.proxyUsername) { store.settings.proxyUsername = $0 }
                    CommitField(title: "Password", value: store.proxyPassword, isSecure: true) { store.setProxyPassword($0) }
                    Note("The password is kept in your Mac’s Keychain.")
                }
            }
        }
    }
}

private struct FoldersPane: View {
    @Environment(\.torrentStore) private var store

    var body: some View {
        @Bindable var store = store
        Pane {
            Section {
                FolderField(title: "Save downloads to", path: $store.settings.defaultSavePath)
                Toggle("Move finished downloads", isOn: $store.settings.moveOnCompletion)
                if store.settings.moveOnCompletion { FolderField(title: "Move to", path: $store.settings.moveCompletedPath) }
            }
            Section {
                Toggle("Add torrents from a folder", isOn: $store.settings.watchFolderEnabled)
                if store.settings.watchFolderEnabled {
                    FolderField(title: "Watched folder", path: $store.settings.watchFolderPath)
                    Toggle("Move the .torrent file to the Trash after adding it", isOn: $store.settings.deleteTorrentFromWatchFolder)
                }
            } footer: { Note("Grove adds every new .torrent file it finds there.") }
        }
    }
}
