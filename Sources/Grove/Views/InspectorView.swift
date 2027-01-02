import Charts
import SwiftUI

struct InspectorView: View {
    @Environment(\.torrentStore) private var store
    @AppStorage("inspectorTab") private var tab = Tab.info

    enum Tab: String { case info, files, connections }

    var body: some View {
        let items = store.selectedItems
        if items.count == 1, let item = items.first {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).font(.headline).lineLimit(3).textSelection(.enabled)
                        Text("\(Formatters.bytes(item.downloadedBytes)) of \(Formatters.bytes(item.totalSize))")
                            .foregroundStyle(GroveColor.textSecondary)
                    }
                    Picker("Section", selection: $tab) {
                        Text("Info").tag(Tab.info)
                        Text("Files").tag(Tab.files)
                        Text("Peers").tag(Tab.connections)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding([.horizontal, .top], 16)
                .padding(.bottom, 4)
                switch tab {
                case .info: InfoTab(item: item)
                case .files: FilesTab(item: item)
                case .connections: ConnectionsTab(item: item)
                }
            }
        } else if items.count > 1 {
            Form {
                Section("\(items.count) selected") {
                    InfoRow("Size", Formatters.bytes(items.reduce(0) { $0 + $1.totalSize }))
                    InfoRow("Download", Formatters.speed(items.reduce(0) { $0 + $1.downloadRate }))
                    InfoRow("Upload", Formatters.speed(items.reduce(0) { $0 + $1.uploadRate }))
                }
            }
            .formStyle(.grouped)
        } else {
            ContentUnavailableView("No selection", systemImage: "sidebar.trailing", description: Text("Select a torrent to see its details."))
        }
    }
}

private struct InfoTab: View {
    @Environment(\.torrentStore) private var store
    let item: TorrentItem

    var body: some View {
        Form {
            Section {
                SeedRulePicker(
                    general: store.settings.generalSeedRule,
                    rule: Binding(get: { store.ownRule(for: item.id) }, set: { store.setSeedRule($0, for: [item.id]) })
                )
                .pickerStyle(.menu)
            } footer: {
                Text(footnote)
                    .foregroundStyle(GroveColor.textSecondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let error = item.errorMessage { Section { ErrorNote(message: error) } }
            Section {
                InfoRow("Download", Formatters.speed(item.downloadRate))
                InfoRow("Upload", Formatters.speed(item.uploadRate))
                if item.state == .downloading { InfoRow("Time left", Formatters.eta(item.etaSeconds)) }
                InfoRow("Uploaded", Formatters.bytes(item.uploadedBytes))
                InfoRow("Ratio", Formatters.ratio(item.ratio))
                if item.isActive && item.speedHistory.count > 1 { SpeedChart(samples: item.speedHistory) }
            }
            Section {
                InfoRow("Folder", FileManager.default.displayName(atPath: item.savePath)).help(item.savePath)
                InfoRow("Category", item.category ?? String(localized: "No Category"))
                InfoRow("Added", item.dateAdded.formatted(date: .abbreviated, time: .shortened))
                if !item.isFinished {
                    Toggle("Download in order", isOn: Binding(get: { item.sequentialDownload }, set: { store.setSequential($0, for: item.id) }))
                }
                Button("Show in Finder", systemImage: "folder") { store.showInFinder([item.id]) }
            }
        }
        .formStyle(.grouped)
    }

    private var footnote: LocalizedStringKey {
        if item.state == .completed { return "Your files stay on this Mac. Grove is no longer uploading them." }
        return store.hasOwnRule(item.id) ? "Only for this torrent." : "General setting: \(store.settings.seedAction.title)."
    }
}

private struct SpeedChart: View {
    let samples: [SpeedSample]

    var body: some View {
        let down = String(localized: "Download"), up = String(localized: "Upload")
        Chart {
            ForEach(samples) { sample in
                LineMark(x: .value("Time", sample.timestamp), y: .value("Speed", sample.downloadRate), series: .value("Kind", down))
                    .foregroundStyle(by: .value("Kind", down))
                LineMark(x: .value("Time", sample.timestamp), y: .value("Speed", sample.uploadRate), series: .value("Kind", up))
                    .foregroundStyle(by: .value("Kind", up))
            }
        }
        .chartForegroundStyleScale([down: GroveColor.success, up: GroveColor.sharing])
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 2)) { value in
                AxisGridLine()
                AxisValueLabel { Text(Formatters.speed(value.as(Int64.self) ?? 0)) }
            }
        }
        .frame(height: 96)
        .accessibilityLabel("Speed during the last minute")
    }
}

private struct FilesTab: View {
    @Environment(\.torrentStore) private var store
    let item: TorrentItem

    var body: some View {
        if item.files.isEmpty {
            ContentUnavailableView("No files yet", systemImage: "doc", description: Text("They appear once Grove gets the torrent’s details."))
        } else {
            List(item.files) { file in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(file.fileName).lineLimit(1).truncationMode(.middle).help(file.path)
                        Text("\(Formatters.bytes(file.size)) · \(Formatters.percent(file.progress))")
                            .font(.subheadline)
                            .foregroundStyle(GroveColor.textSecondary)
                    }
                    Spacer(minLength: 0)
                    Picker("Priority of \(file.fileName)", selection: Binding(
                        get: { file.priority },
                        set: { store.setFilePriority(torrentID: item.id, fileID: file.id, priority: $0) }
                    )) {
                        ForEach(FilePriority.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                .padding(.vertical, 2)
            }
        }
    }
}

private struct ConnectionsTab: View {
    let item: TorrentItem

    var body: some View {
        List {
            Section("Peers: \(item.peersConnected + item.seedsConnected)") {
                if item.peers.isEmpty { Text("Nobody connected").foregroundStyle(GroveColor.textSecondary) }
                ForEach(item.peers) { peer in
                    line(peer.address, "\(peer.client) · \(Formatters.percent(peer.progress))", "↓ \(Formatters.speed(peer.downloadRate))\n↑ \(Formatters.speed(peer.uploadRate))")
                }
            }
            Section("Trackers") {
                if item.trackers.isEmpty { Text("None").foregroundStyle(GroveColor.textSecondary) }
                ForEach(item.trackers) { tracker in
                    line(URL(string: tracker.url)?.host() ?? tracker.url, status(tracker), nil).help(tracker.url)
                }
            }
        }
    }

    private func status(_ tracker: TrackerEntry) -> String {
        if !tracker.message.isEmpty { return tracker.message }
        switch tracker.status {
        case "Working": return String(localized: "Connected")
        case "Error": return String(localized: "Error")
        default: return String(localized: "Waiting")
        }
    }

    private func line(_ title: String, _ detail: String, _ trailing: String?) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                Text(detail).font(.subheadline).foregroundStyle(GroveColor.textSecondary).lineLimit(2)
            }
            Spacer(minLength: 4)
            if let trailing {
                Text(trailing).font(.subheadline.monospacedDigit()).multilineTextAlignment(.trailing).foregroundStyle(GroveColor.textSecondary)
            }
        }
        .padding(.vertical, 2)
    }
}
