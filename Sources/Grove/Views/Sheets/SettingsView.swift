import SwiftUI

struct SettingsView: View {
    @Environment(TorrentStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var store = store

        VStack(spacing: 0) {
            HStack {
                Text("Settings")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(GroveColors.textPrimary)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider().background(GroveColors.divider)

            TabView {
                Form {
                    TextField("Default save folder", text: $store.settings.defaultSavePath)
                    Toggle("Move completed downloads", isOn: $store.settings.moveOnCompletion)
                    if store.settings.moveOnCompletion {
                        TextField("Completed folder", text: $store.settings.moveCompletedPath)
                    }
                    Toggle("Keep running in menu bar when window closes", isOn: $store.settings.keepRunningInMenuBar)
                    Toggle("Launch at login", isOn: $store.settings.launchAtLogin)
                    Toggle("Prevent sleep while active", isOn: $store.settings.preventSleepWhileActive)
                    Toggle("Notify when downloads complete", isOn: $store.settings.notifyOnCompletion)
                }
                .formStyle(.grouped)
                .tabItem { Label("General", systemImage: "gearshape") }

                Form {
                    TextField("Listen port", value: $store.settings.listenPort, format: .number)
                    Toggle("DHT (Distributed Hash Table)", isOn: $store.settings.enableDHT)
                    Toggle("PEX (Peer Exchange)", isOn: $store.settings.enablePEX)
                    Toggle("Local Peer Discovery (LPD)", isOn: $store.settings.enableLPD)
                    Toggle("UPnP / NAT-PMP port mapping", isOn: $store.settings.enableUPnP)
                    Picker("Encryption", selection: $store.settings.encryptionMode) {
                        ForEach(EncryptionMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                }
                .formStyle(.grouped)
                .tabItem { Label("Network", systemImage: "network") }

                Form {
                    Section("Global Limits (0 = unlimited)") {
                        TextField("Download limit (KB/s)", value: $store.settings.globalDownloadLimitKBps, format: .number)
                        TextField("Upload limit (KB/s)", value: $store.settings.globalUploadLimitKBps, format: .number)
                    }
                    Section("Alternate Scheduled Limits") {
                        Toggle("Use alternate speed limits", isOn: $store.settings.useAltSpeedLimits)
                        TextField("Alt download (KB/s)", value: $store.settings.altDownloadLimitKBps, format: .number)
                        TextField("Alt upload (KB/s)", value: $store.settings.altUploadLimitKBps, format: .number)
                        Toggle("Schedule alternate limits", isOn: $store.settings.scheduleAltLimits)
                        if store.settings.scheduleAltLimits {
                            Stepper("Start hour: \(store.settings.altScheduleStartHour):00", value: $store.settings.altScheduleStartHour, in: 0...23)
                            Stepper("End hour: \(store.settings.altScheduleEndHour):00", value: $store.settings.altScheduleEndHour, in: 0...23)
                        }
                    }
                    Section("Queue & Seeding") {
                        Stepper("Max active downloads: \(store.settings.maxActiveDownloads)", value: $store.settings.maxActiveDownloads, in: 1...30)
                        Stepper("Max active seeds: \(store.settings.maxActiveSeeds)", value: $store.settings.maxActiveSeeds, in: 1...30)
                        Toggle("Stop seeding at ratio", isOn: $store.settings.enableSeedRatioLimit)
                        if store.settings.enableSeedRatioLimit {
                            TextField("Target ratio", value: $store.settings.defaultSeedRatioLimit, format: .number)
                        }
                        Toggle("Stop seeding after time (minutes)", isOn: $store.settings.enableSeedTimeLimit)
                        if store.settings.enableSeedTimeLimit {
                            TextField("Minutes", value: $store.settings.defaultSeedTimeMinutes, format: .number)
                        }
                    }
                }
                .formStyle(.grouped)
                .tabItem { Label("Speed", systemImage: "speedometer") }

                Form {
                    Section("Proxy") {
                        Picker("Proxy type", selection: $store.settings.proxyKind) {
                            ForEach(ProxyKind.allCases) { kind in
                                Text(kind.rawValue).tag(kind)
                            }
                        }
                        if store.settings.proxyKind != .none {
                            TextField("Host", text: $store.settings.proxyHost)
                            TextField("Port", value: $store.settings.proxyPort, format: .number)
                        }
                        if store.settings.proxyKind == .socks5Auth || store.settings.proxyKind == .httpAuth {
                            TextField("Username", text: $store.settings.proxyUsername)
                            SecureField("Password", text: $store.settings.proxyPassword)
                        }
                    }
                    Section("VPN / Network Interface Binding") {
                        TextField("Bind to interface (e.g. utun4, en0, Any)", text: $store.settings.boundInterface)
                        Toggle("Pause all traffic if bound interface drops", isOn: $store.settings.pauseOnInterfaceDrop)
                    }
                }
                .formStyle(.grouped)
                .tabItem { Label("Privacy", systemImage: "lock.shield") }

                Form {
                    Toggle("Watch folder for .torrent files", isOn: $store.settings.watchFolderEnabled)
                    TextField("Watch folder path", text: $store.settings.watchFolderPath)
                    Toggle("Delete .torrent after adding", isOn: $store.settings.deleteTorrentFromWatchFolder)
                }
                .formStyle(.grouped)
                .tabItem { Label("Automation", systemImage: "folder.badge.gearshape") }
            }
            .padding(.bottom, 12)
        }
        .frame(width: 560, height: 470)
        .background(GroveColors.canvasElevated)
        .preferredColorScheme(.dark)
    }
}
