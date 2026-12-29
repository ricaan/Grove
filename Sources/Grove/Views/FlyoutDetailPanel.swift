import SwiftUI

enum DetailTab: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case files = "Files"
    case trackers = "Trackers"
    case peers = "Peers"
    case pieces = "Pieces"
    case speed = "Speed"

    var id: String { rawValue }
}

struct FlyoutDetailPanel: View {
    @Environment(TorrentStore.self) private var store
    let item: TorrentItem
    @State private var selectedTab: DetailTab = .overview

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(GroveColors.textPrimary)
                        .lineLimit(2)
                    Text("\(item.state.displayLabel) · \(Formatters.percent(item.progress)) · \(Formatters.bytes(item.totalSize))")
                        .font(.system(size: 11.5))
                        .foregroundStyle(GroveColors.textSecondary)
                }
                Spacer()
                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        store.showFlyoutDetail = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(GroveColors.textSecondary)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.white.opacity(0.10)))
                }
                .buttonStyle(.plain)
            }
            .padding(16)

            // Tab Bar
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(DetailTab.allCases) { tab in
                        let active = selectedTab == tab
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                selectedTab = tab
                            }
                        } label: {
                            Text(tab.rawValue)
                                .font(.system(size: 11.5, weight: active ? .semibold : .regular))
                                .foregroundStyle(active ? GroveColors.activePillText : GroveColors.textSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    Capsule()
                                        .fill(active ? GroveColors.activePill : Color.white.opacity(0.06))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.bottom, 12)

            Divider()
                .background(GroveColors.divider)

            // Content
            ScrollView(.vertical, showsIndicators: false) {
                Group {
                    switch selectedTab {
                    case .overview: overviewTab
                    case .files: filesTab
                    case .trackers: trackersTab
                    case .peers: peersTab
                    case .pieces: piecesTab
                    case .speed: speedTab
                    }
                }
                .padding(16)
            }

            Divider()
                .background(GroveColors.divider)

            // Footer Actions
            HStack(spacing: 8) {
                if item.state == .paused || item.state == .stopped {
                    footerButton("Resume", icon: "play.fill") { store.resumeTorrent(item.id) }
                } else {
                    footerButton("Pause", icon: "pause.fill") { store.pauseTorrent(item.id) }
                }
                footerButton("Recheck", icon: "arrow.triangle.2.circlepath") { store.forceRecheck(item.id) }
                Spacer()
                footerButton("Remove", icon: "trash", isDanger: true) {
                    store.removeTorrent(item.id, deleteFiles: false)
                }
            }
            .padding(12)
        }
        .frame(width: 340)
        .frame(maxHeight: 540)
        .floatingGlass(clearGlass: store.settings.clearGlass, cornerRadius: GroveRadii.panel)
    }

    // MARK: - Tabs

    private var overviewTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                statBox("Download", Formatters.speed(item.downloadRate), color: GroveColors.forest)
                statBox("Upload", Formatters.speed(item.uploadRate), color: GroveColors.duskBlue)
                statBox("Downloaded", Formatters.bytes(item.downloadedBytes))
                statBox("Uploaded", Formatters.bytes(item.uploadedBytes))
                statBox("Ratio", Formatters.ratio(item.ratio))
                statBox("ETA", Formatters.eta(item.etaSeconds))
            }

            Divider().background(GroveColors.divider)

            infoRow("Save path", item.savePath)
            infoRow("Category", item.category ?? "None")
            infoRow("Queue", "#\(item.queuePosition)")
            infoRow("Pieces", "\(item.pieceStates.filter { $0 == 2 }.count) / \(item.pieceCount)")
            infoRow("Sequential", item.sequentialDownload ? "Enabled" : "Off")
            infoRow("Info Hash", item.id)

            Toggle("Sequential download", isOn: Binding(
                get: { item.sequentialDownload },
                set: { _ in store.toggleSequential(item.id) }
            ))
            .toggleStyle(.switch)
            .font(.system(size: 12))
            .foregroundStyle(GroveColors.textPrimary)
        }
    }

    private var filesTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(item.files) { file in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(file.fileName)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(GroveColors.textPrimary)
                            .lineLimit(1)
                        Spacer()
                        Picker("", selection: Binding(
                            get: { file.priority },
                            set: { store.setFilePriority(torrentID: item.id, fileID: file.id, priority: $0) }
                        )) {
                            ForEach(FilePriority.allCases) { p in
                                Text(p.label).tag(p)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .frame(width: 78)
                    }
                    HStack {
                        Text("\(Formatters.bytes(file.downloaded)) / \(Formatters.bytes(file.size))")
                            .font(.system(size: 10.5))
                            .foregroundStyle(GroveColors.textMuted)
                        Spacer()
                        Text(Formatters.percent(file.progress))
                            .font(.system(size: 10.5, weight: .medium, design: .rounded))
                            .foregroundStyle(GroveColors.textSecondary)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.08)).frame(height: 3)
                            Capsule().fill(GroveColors.forest).frame(width: max(2, geo.size.width * file.progress), height: 3)
                        }
                    }.frame(height: 3)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.05)))
            }
        }
    }

    private var trackersTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            if item.trackers.isEmpty {
                Text("No trackers reported yet.")
                    .font(.system(size: 12))
                    .foregroundStyle(GroveColors.textMuted)
            }
            ForEach(item.trackers) { tr in
                VStack(alignment: .leading, spacing: 4) {
                    Text(tr.url)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(GroveColors.textPrimary)
                        .lineLimit(1)
                    HStack(spacing: 10) {
                        Text(tr.status)
                            .foregroundStyle(tr.status == "Working" ? GroveColors.forest : GroveColors.textSecondary)
                        Text("S: \(tr.seeds)")
                        Text("L: \(tr.leechers)")
                        Text("Tier \(tr.tier)")
                    }
                    .font(.system(size: 10.5))
                    .foregroundStyle(GroveColors.textMuted)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.05)))
            }
        }
    }

    private var peersTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            if item.peers.isEmpty {
                Text("No connected peers.")
                    .font(.system(size: 12))
                    .foregroundStyle(GroveColors.textMuted)
            }
            ForEach(item.peers) { peer in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(peer.address) · \(peer.countryCode)")
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(GroveColors.textPrimary)
                        Text("\(peer.client) · \(Formatters.percent(peer.progress))")
                            .font(.system(size: 10.5))
                            .foregroundStyle(GroveColors.textMuted)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("↓ \(Formatters.speed(peer.downloadRate))")
                            .foregroundStyle(GroveColors.forest)
                        Text("↑ \(Formatters.speed(peer.uploadRate))")
                            .foregroundStyle(GroveColors.duskBlue)
                    }
                    .font(.system(size: 10.5, design: .rounded))
                }
                .padding(9)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.05)))
            }
        }
    }

    private var piecesTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pieces Map (\(item.pieceStates.filter { $0 == 2 }.count) complete of \(item.pieceCount))")
                .font(.system(size: 11.5))
                .foregroundStyle(GroveColors.textSecondary)

            let cols = Array(repeating: GridItem(.flexible(), spacing: 3), count: 16)
            LazyVGrid(columns: cols, spacing: 3) {
                ForEach(Array(item.pieceStates.enumerated()), id: \.offset) { _, state in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(pieceColor(state))
                        .frame(height: 11)
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.28)))

            HStack(spacing: 14) {
                legendDot(GroveColors.forest, "Complete")
                legendDot(GroveColors.accentOrange, "Downloading")
                legendDot(Color.white.opacity(0.12), "Missing")
            }
            .font(.system(size: 10.5))
            .foregroundStyle(GroveColors.textMuted)
        }
    }

    private var speedTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Recent transfer speed")
                .font(.system(size: 11.5))
                .foregroundStyle(GroveColors.textSecondary)

            SpeedSparklineChart(samples: item.speedHistory)
                .frame(height: 140)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.28)))

            HStack(spacing: 14) {
                legendDot(GroveColors.forest, "Download (\(Formatters.speed(item.downloadRate)))")
                legendDot(GroveColors.duskBlue, "Upload (\(Formatters.speed(item.uploadRate)))")
            }
            .font(.system(size: 10.5))
            .foregroundStyle(GroveColors.textSecondary)
        }
    }

    // MARK: - Helpers

    private func pieceColor(_ state: UInt8) -> Color {
        switch state {
        case 2: return GroveColors.forest
        case 1: return GroveColors.accentOrange
        default: return Color.white.opacity(0.10)
        }
    }

    private func legendDot(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 8, height: 8)
            Text(label)
        }
    }

    private func statBox(_ title: String, _ value: String, color: Color = GroveColors.textPrimary) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(GroveColors.textMuted)
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(color)
                .lineLimit(1)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.05)))
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(GroveColors.textMuted)
                .frame(width: 80, alignment: .leading)
            Text(value)
                .font(.system(size: 11.5))
                .foregroundStyle(GroveColors.textPrimary)
                .textSelection(.enabled)
                .lineLimit(2)
            Spacer()
        }
    }

    private func footerButton(_ title: String, icon: String, isDanger: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11))
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
            }
            .foregroundStyle(isDanger ? GroveColors.danger : GroveColors.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isDanger ? GroveColors.danger.opacity(0.12) : Color.white.opacity(0.08))
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Lightweight Speed Sparkline Chart

struct SpeedSparklineChart: View {
    let samples: [SpeedSample]

    var body: some View {
        GeometryReader { geo in
            let maxRate = max(
                1,
                samples.map { max($0.downloadRate, $0.uploadRate) }.max() ?? 1
            )

            ZStack {
                // Grid lines
                VStack {
                    Divider().background(Color.white.opacity(0.07))
                    Spacer()
                    Divider().background(Color.white.opacity(0.07))
                    Spacer()
                    Divider().background(Color.white.opacity(0.07))
                }

                if samples.count > 1 {
                    linePath(values: samples.map(\.downloadRate), maxValue: maxRate, size: geo.size)
                        .stroke(GroveColors.forest, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    linePath(values: samples.map(\.uploadRate), maxValue: maxRate, size: geo.size)
                        .stroke(GroveColors.duskBlue, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                } else {
                    Text("Collecting speed samples…")
                        .font(.system(size: 11.5))
                        .foregroundStyle(GroveColors.textMuted)
                }
            }
        }
    }

    private func linePath(values: [Int64], maxValue: Int64, size: CGSize) -> Path {
        Path { path in
            guard values.count > 1 else { return }
            let stepX = size.width / CGFloat(values.count - 1)
            for (index, val) in values.enumerated() {
                let x = CGFloat(index) * stepX
                let y = size.height - (CGFloat(val) / CGFloat(maxValue)) * (size.height - 8) - 4
                if index == 0 {
                    path.move(to: CGPoint(x: x, y: y))
                } else {
                    path.addLine(to: CGPoint(x: x, y: y))
                }
            }
        }
    }
}
