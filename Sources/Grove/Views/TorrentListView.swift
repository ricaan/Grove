import SwiftUI

struct TorrentListView: View {
    @Environment(TorrentStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            topHeaderBar
                .padding(.horizontal, 22)
                .padding(.top, 38)
                .padding(.bottom, 12)

            if (store.showingSamplePreview || !store.engineConnected) && !store.settings.focusMode {
                sampleDataBanner
                    .padding(.horizontal, 24)
                    .padding(.bottom, 12)
            }

            Divider()
                .background(GroveColors.divider)

            if store.filteredTorrents.isEmpty {
                emptyState
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        ForEach(store.filteredTorrents) { item in
                            TorrentCardRow(
                                item: item,
                                isSelected: store.selectedTorrentID == item.id && store.showFlyoutDetail,
                                onSelect: {
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                                        if store.selectedTorrentID == item.id && store.showFlyoutDetail {
                                            store.showFlyoutDetail = false
                                        } else {
                                            store.selectedTorrentID = item.id
                                            store.showFlyoutDetail = true
                                        }
                                    }
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 18)
                }
            }
        }
    }

    private var topHeaderBar: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(store.sidebarFilter.title)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(GroveColors.textPrimary)
                    .lineLimit(1)

                if !store.settings.focusMode {
                    HStack(spacing: 10) {
                        Label(Formatters.speed(store.totalDownloadRate), systemImage: "arrow.down")
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(GroveColors.forest)
                            .lineLimit(1)
                        Label(Formatters.speed(store.totalUploadRate), systemImage: "arrow.up")
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(GroveColors.duskBlue)
                            .lineLimit(1)
                        Text("\(store.activeTorrents.count) active")
                            .font(.system(size: 11.5))
                            .foregroundStyle(GroveColors.textMuted)
                            .lineLimit(1)
                    }
                }
            }
            .layoutPriority(1)

            Spacer(minLength: 8)

            // Flexible Filter Field
            HStack(spacing: 6) {
                Image(systemName: "line.3.horizontal.decrease")
                    .font(.system(size: 11))
                    .foregroundStyle(GroveColors.textMuted)
                TextField("Filter…", text: Binding(
                    get: { store.searchQuery },
                    set: { store.searchQuery = $0 }
                ))
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(GroveColors.textPrimary)
                .frame(minWidth: 70, idealWidth: 115, maxWidth: 160)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.05))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(GroveColors.borderSoft, lineWidth: 1)
                    )
            )

            // Sort Menu (adapts cleanly when narrow)
            Menu {
                ForEach(TorrentSortOrder.allCases) { order in
                    Button {
                        if store.sortOrder == order {
                            store.sortAscending.toggle()
                        } else {
                            store.sortOrder = order
                            store.sortAscending = true
                        }
                    } label: {
                        HStack {
                            Text(order.rawValue)
                            if store.sortOrder == order {
                                Image(systemName: store.sortAscending ? "chevron.up" : "chevron.down")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 11))
                    Text(store.sortOrder.rawValue)
                        .font(.system(size: 12))
                        .lineLimit(1)
                }
                .foregroundStyle(GroveColors.textSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.05))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(GroveColors.borderSoft, lineWidth: 1)
                        )
                )
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            // Add Button (always fully visible)
            Button {
                store.openAddSheet()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text("Add")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(GroveColors.activePillText)
                .padding(.horizontal, 13)
                .padding(.vertical, 6.5)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(GroveColors.activePill)
                )
            }
            .buttonStyle(.plain)
            .fixedSize()
            .layoutPriority(2)
        }
    }

    private var sampleDataBanner: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(GroveColors.accentOrange)
                .frame(width: 7, height: 7)
            Text("Sample data preview")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(GroveColors.textPrimary)
            Text(store.engineConnected ? "Showing sample cards for UI preview." : store.engineStatusText)
                .font(.system(size: 12))
                .foregroundStyle(GroveColors.textSecondary)
            Spacer()
            if store.showingSamplePreview && store.engineConnected {
                Button("Clear preview") {
                    store.clearSamplePreview()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(GroveColors.accentOrange)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(GroveColors.accentOrange.opacity(0.09))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(GroveColors.accentOrange.opacity(0.24), lineWidth: 1)
                )
        )
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "tray")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(GroveColors.textMuted)
            Text("No transfers match this view")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(GroveColors.textSecondary)
            Text("Drop a .torrent file, paste a magnet link, or click Add.")
                .font(.system(size: 12.5))
                .foregroundStyle(GroveColors.textMuted)
            if store.torrents.isEmpty && store.engineConnected {
                Button("Load Sample Preview") {
                    store.loadSamplePreview()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(GroveColors.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(GroveColors.borderSoft, lineWidth: 1))
                )
                .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Torrent Card Row

struct TorrentCardRow: View {
    @Environment(TorrentStore.self) private var store
    let item: TorrentItem
    let isSelected: Bool
    let onSelect: () -> Void

    @State private var isHovered = false

    private var progressColor: Color {
        switch item.state {
        case .downloading, .fetchingMetadata:
            return GroveColors.forest
        case .seeding:
            return GroveColors.duskBlue
        case .completed:
            return GroveColors.forest.opacity(0.75)
        case .error:
            return GroveColors.danger
        case .checking:
            return GroveColors.amber
        case .paused, .stopped, .queued:
            return GroveColors.mist.opacity(0.55)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            // Top Row: Icon, Name, Badges, Quick Actions
            HStack(alignment: .center, spacing: 12) {
                stateIconBadge

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(item.name)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(GroveColors.textPrimary)
                            .lineLimit(1)

                        if item.isSample {
                            Text("SAMPLE")
                                .font(.system(size: 9, weight: .semibold))
                                .tracking(0.6)
                                .foregroundStyle(GroveColors.accentOrange.opacity(0.95))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(GroveColors.accentOrange.opacity(0.14))
                                )
                        }

                        if item.sequentialDownload {
                            Text("SEQ")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(GroveColors.textSecondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(Color.white.opacity(0.08))
                                )
                        }
                    }

                    HStack(spacing: 10) {
                        Text("\(Formatters.bytes(item.downloadedBytes)) of \(Formatters.bytes(item.totalSize))")
                        Text("·")
                        Text(item.state.displayLabel)
                            .foregroundStyle(progressColor)
                        if let category = item.category {
                            Text("·")
                            Text(category)
                        }
                    }
                    .font(.system(size: 11.5))
                    .foregroundStyle(GroveColors.textSecondary)
                }

                Spacer()

                // Speed & ETA readout
                if !store.settings.focusMode {
                    VStack(alignment: .trailing, spacing: 3) {
                        HStack(spacing: 10) {
                            if item.downloadRate > 0 {
                                Label(Formatters.speed(item.downloadRate), systemImage: "arrow.down")
                                    .foregroundStyle(GroveColors.forest)
                            }
                            if item.uploadRate > 0 {
                                Label(Formatters.speed(item.uploadRate), systemImage: "arrow.up")
                                    .foregroundStyle(GroveColors.duskBlue)
                            }
                            if item.downloadRate == 0 && item.uploadRate == 0 {
                                Text(Formatters.percent(item.progress))
                                    .foregroundStyle(GroveColors.textSecondary)
                            }
                        }
                        .font(.system(size: 12, weight: .medium, design: .rounded))

                        HStack(spacing: 8) {
                            if let eta = item.etaSeconds {
                                Text("ETA \(Formatters.eta(eta))")
                            }
                            Text("Ratio \(Formatters.ratio(item.ratio))")
                        }
                        .font(.system(size: 11))
                        .foregroundStyle(GroveColors.textMuted)
                    }
                }

                // Hover Quick Controls
                HStack(spacing: 4) {
                    if !item.files.isEmpty && item.files.allSatisfy({ $0.priority == .skip }) {
                        Button {
                            store.awaitingFileSelectionTorrentID = item.id
                        } label: {
                            Text("Choose files")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(GroveColors.activePillText)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(GroveColors.activePill)
                                )
                        }
                        .buttonStyle(.plain)
                        .help("Select which files to download")
                    } else if item.state == .paused || item.state == .stopped {
                        quickIconButton("play.fill", help: "Resume") {
                            store.resumeTorrent(item.id)
                        }
                    } else {
                        quickIconButton("pause.fill", help: "Pause") {
                            store.pauseTorrent(item.id)
                        }
                    }

                    quickIconButton("info.circle", help: "Quick details") {
                        onSelect()
                    }
                }
                .opacity((!item.files.isEmpty && item.files.allSatisfy({ $0.priority == .skip })) || isHovered || isSelected ? 1 : 0.45)
            }

            // Thin progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.08))
                        .frame(height: 3.5)
                    Capsule()
                        .fill(progressColor)
                        .frame(width: max(4, geo.size.width * min(1, max(0, item.progress))), height: 3.5)
                        .animation(.easeOut(duration: 0.35), value: item.progress)
                }
            }
            .frame(height: 3.5)

            // Subtle bottom metadata line
            if !store.settings.focusMode {
                HStack(spacing: 14) {
                    Text(Formatters.percent(item.progress))
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(GroveColors.textSecondary)
                    Text("\(item.seedsConnected) (\(item.seedsTotal)) seeds")
                        .font(.system(size: 11))
                        .foregroundStyle(GroveColors.textMuted)
                    Text("\(item.peersConnected) (\(item.peersTotal)) peers")
                        .font(.system(size: 11))
                        .foregroundStyle(GroveColors.textMuted)
                    Spacer()
                    Text("#\(item.queuePosition)")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(GroveColors.textMuted)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: GroveRadii.card, style: .continuous)
                .fill(isSelected ? GroveColors.cardFillSelected : (isHovered ? GroveColors.cardFillHover : GroveColors.cardFill))
                .overlay(
                    RoundedRectangle(cornerRadius: GroveRadii.card, style: .continuous)
                        .strokeBorder(isSelected ? GroveColors.borderStrong : GroveColors.borderSoft, lineWidth: 1)
                )
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
        .contextMenu {
            if item.state == .paused || item.state == .stopped {
                Button("Resume") { store.resumeTorrent(item.id) }
            } else {
                Button("Pause") { store.pauseTorrent(item.id) }
            }
            Button("Stop") { store.stopTorrent(item.id) }
            Button("Force Recheck") { store.forceRecheck(item.id) }
            Divider()
            Button(item.sequentialDownload ? "Disable Sequential Download" : "Enable Sequential Download") {
                store.toggleSequential(item.id)
            }
            Button("Move Up in Queue") { store.moveQueue(torrentID: item.id, delta: -1) }
            Button("Move Down in Queue") { store.moveQueue(torrentID: item.id, delta: 1) }
            Divider()
            Button("Remove (Keep Files)") { store.removeTorrent(item.id, deleteFiles: false) }
            Button("Remove & Delete Files", role: .destructive) { store.removeTorrent(item.id, deleteFiles: true) }
        }
    }

    private var stateIconBadge: some View {
        let iconName: String
        switch item.state {
        case .downloading: iconName = "arrow.down"
        case .seeding: iconName = "arrow.up"
        case .completed: iconName = "checkmark"
        case .paused: iconName = "pause"
        case .stopped: iconName = "stop"
        case .checking: iconName = "magnifyingglass"
        case .fetchingMetadata: iconName = "sparkles"
        case .queued: iconName = "clock"
        case .error: iconName = "exclamationmark"
        }

        return ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(progressColor.opacity(0.14))
                .frame(width: 34, height: 34)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(progressColor.opacity(0.24), lineWidth: 1)
                )
            Image(systemName: iconName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(progressColor)
        }
    }

    private func quickIconButton(_ systemImage: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(GroveColors.textPrimary)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                )
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
