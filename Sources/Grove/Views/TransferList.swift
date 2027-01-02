import SwiftUI

struct TransferList: View {
    @Environment(\.torrentStore) private var store
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        @Bindable var store = store
        let items = store.visibleTorrents
        Table(of: TorrentItem.self, selection: $store.selection, sortOrder: $store.sortOrder) {
            TableColumn("Name", value: \.name) { NameCell(item: $0) }
                .width(min: 190, ideal: 220)
            TableColumn("Speed", value: \.mainRate) { item in
                figure(item.mainRate > 0 ? Formatters.speed(item.mainRate) : "—")
            }
            .width(min: 76, ideal: 84, max: 92)
            .alignment(.trailing)
            TableColumn("Time Left", value: \.etaSortKey) { item in
                figure(item.state == .downloading ? Formatters.eta(item.etaSeconds) : "—")
            }
            .width(min: 64, ideal: 84, max: 92)
            .alignment(.trailing)
            TableColumn("Size", value: \.totalSize) { item in
                figure(item.totalSize > 0 ? Formatters.bytes(item.totalSize) : "—")
            }
            .width(min: 64, ideal: 76, max: 84)
            .alignment(.trailing)
        } rows: {
            ForEach(items) { item in
                TableRow(item).draggable(item.id)
            }
            .dropDestination(for: String.self) { index, ids in
                if let id = ids.first { store.moveInQueue(id, toVisibleIndex: index) }
            }
        }
        .alternatingRowBackgrounds(.disabled)
        .contextMenu(forSelectionType: String.self) { ids in
            if !ids.isEmpty { TransferActions(ids: ids) }
        } primaryAction: { store.showInFinder($0) }
        .onDeleteCommand { store.remove(store.selection, undoManager: undoManager) }
        .overlay { if items.isEmpty { empty } }
        .searchable(text: $store.searchQuery, isPresented: $store.isSearching, prompt: "Search transfers")
    }

    private func figure(_ text: String) -> some View {
        Text(text)
            .monospacedDigit()
            .lineLimit(1)
            .rowTint(GroveColor.textSecondary)
    }

    @ViewBuilder private var empty: some View {
        if store.torrents.isEmpty {
            ContentUnavailableView {
                Label("Add your first download", systemImage: "arrow.down.circle")
            } description: {
                Text("Drop a .torrent file here or paste a magnet link.")
            } actions: {
                Button("Add Torrent…") { store.openAddSheet() }
                    .mainAction()
                    .controlSize(.large)
            }
        } else if !store.searchQuery.isEmpty {
            ContentUnavailableView.search(text: store.searchQuery)
        } else {
            ContentUnavailableView("Nothing here", systemImage: (store.sidebar ?? .all).systemImage)
        }
    }
}

private struct NameCell: View {
    @Environment(\.torrentStore) private var store
    let item: TorrentItem

    var body: some View {
        let color = GroveColor.of(item.state)
        HStack(spacing: 12) {
            Image(systemName: item.state.systemImage)
                .fontWeight(.semibold)
                .rowTint(color)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(item.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                if item.state != .completed { TransferBar(progress: item.progress, color: color) }
                Text(status)
                    .font(.subheadline)
                    .lineLimit(1)
                    .rowTint(item.state == .error ? GroveColor.error : GroveColor.textSecondary)
            }
        }
        .padding(.vertical, 6)
        .help(item.name)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.name)
        .accessibilityValue(status)
    }

    private var status: String {
        let percent = Formatters.percent(item.progress)
        switch item.state {
        case .error: return item.errorMessage ?? item.state.label
        case .seeding: return "\(item.state.label) · \(store.sharingRule(for: item).summary)"
        case .completed: return String(localized: "Done · not sharing")
        case .fetchingMetadata: return item.state.label
        case _ where item.needsFileSelection: return String(localized: "Choose files in the inspector to start")
        default: return item.isFinished ? item.state.label : "\(item.state.label) · \(percent)"
        }
    }
}

/// The same commands in the context menu and in the Transfer menu.
struct TransferActions: View {
    @Environment(\.torrentStore) private var store
    let ids: Set<String>
    var inMenuBar = false

    private var items: [TorrentItem] { store.torrents.filter { ids.contains($0.id) } }

    var body: some View {
        Button("Pause") { store.pause(ids) }
            .keyboardShortcut(inMenuBar ? KeyboardShortcut("p", modifiers: [.command, .option]) : nil)
            .disabled(!items.contains { !$0.isPaused })
        Button("Resume") { store.resume(ids) }
            .keyboardShortcut(inMenuBar ? KeyboardShortcut("r", modifiers: [.command, .option]) : nil)
            .disabled(!items.contains(where: \.isPaused))
        Divider()
        Menu("When Done") {
            Picker("When Done", selection: ruleBinding) {
                Text("General Setting").tag(SeedAction?.none)
                ForEach(SeedAction.allCases) { Text($0.title).tag(SeedAction?.some($0)) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
        .disabled(ids.isEmpty)
        Menu("Category") {
            Button("No Category") { store.setCategory(nil, for: ids) }
            if !store.categories.isEmpty { Divider() }
            ForEach(store.categories, id: \.self) { name in
                Button(name) { store.setCategory(name, for: ids) }
            }
        }
        .disabled(ids.isEmpty)
        Divider()
        Button("Move Up in Queue") { move(-1) }.disabled(!canMove)
        Button("Move Down in Queue") { move(1) }.disabled(!canMove)
        Button("Check Files Again") { store.recheck(ids) }.disabled(ids.isEmpty)
        if !inMenuBar {
            Divider()
            Button("Show in Finder") { store.showInFinder(ids) }
        }
        Divider()
        Button("Remove from List") { store.remove(ids, undoManager: NSApp.keyWindow?.undoManager) }
            .disabled(ids.isEmpty)
        Button("Move Files to Trash…", role: .destructive) { store.askToTrash(ids) }
            .disabled(ids.isEmpty)
    }

    private var canMove: Bool { items.count == 1 && items[0].queuePosition >= 0 }

    private func move(_ delta: Int) { if let id = ids.first { store.moveInQueue(id, by: delta) } }

    private var ruleBinding: Binding<SeedAction?> {
        Binding(
            get: { ids.first.flatMap(store.ownRule)?.action },
            set: { action in
                let general = store.settings.generalSeedRule
                store.setSeedRule(action.map { SeedRule(action: $0, ratio: general.ratio, minutes: general.minutes) }, for: ids)
            }
        )
    }
}
