import SwiftUI

struct MainView: View {
    @Environment(\.torrentStore) private var store
    @AppStorage("showInspector") private var showInspector = true
    @State private var isNarrow = false
    /// macOS closes the inspector by itself when the window shrinks. That is not the user's
    /// choice, so it is not saved, and it is undone when there is room again.
    @State private var closedBySystem = false

    private var hasRoomForInspector: Bool {
        !isNarrow && store.sidebar != .activity && !store.torrents.isEmpty
    }

    private var inspectorShown: Binding<Bool> {
        Binding(
            get: { showInspector && hasRoomForInspector && !closedBySystem },
            set: { shown in
                guard hasRoomForInspector else { return }
                closedBySystem = !shown
                if shown { showInspector = true }
            }
        )
    }

    var body: some View {
        @Bindable var store = store
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 240)
        } detail: {
            Group {
                if store.sidebar == .activity { ActivityView() } else { TransferList() }
            }
            .safeAreaInset(edge: .top, spacing: 0) { banner }
            .navigationTitle((store.sidebar ?? .all).title)
            .navigationSubtitle(subtitle)
            .inspector(isPresented: inspectorShown) {
                InspectorView().inspectorColumnWidth(min: 250, ideal: 280, max: 380)
            }
            .toolbar { toolbar }
            // List plus inspector, without the sidebar: both need room for their content.
            .onGeometryChange(for: Bool.self) { $0.size.width < 780 } action: { narrow in
                isNarrow = narrow
                if !narrow { closedBySystem = false }
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            let accepted = urls.filter { $0.pathExtension.lowercased() == "torrent" || $0.scheme == "magnet" }
            accepted.forEach(store.handleExternalURL)
            return !accepted.isEmpty
        }
        .sheet(isPresented: $store.showAddSheet, onDismiss: store.addSheetClosed) { AddTorrentSheet() }
        .sheet(isPresented: $store.showCreateSheet) { CreateTorrentSheet() }
        .sheet(isPresented: Binding(
            get: { store.awaitingFileSelectionID != nil && !store.showAddSheet },
            set: { if !$0 { store.postponeFileChoice() } }
        )) {
            if let item = store.awaitingFileSelectionID.flatMap(store.item) { ChooseFilesSheet(item: item) }
        }
        .alert(
            "Move files to the Trash?",
            isPresented: Binding(get: { !store.pendingTrash.isEmpty }, set: { if !$0 { store.pendingTrash = [] } }),
            presenting: store.pendingTrash
        ) { items in
            Button("Move to Trash", role: .destructive) { store.trash(items) }
            Button("Cancel", role: .cancel) {}
        } message: { items in
            let size = Formatters.bytes(items.reduce(0) { $0 + $1.downloadedBytes })
            if items.count == 1 {
                Text("“\(items[0].name)” will be removed from Grove and its files (\(size)) will go to the Trash.")
            } else {
                Text("\(items.count) torrents will be removed from Grove and their files (\(size)) will go to the Trash.")
            }
        }
    }

    private var subtitle: String {
        store.torrents.isEmpty
            ? String(localized: "No transfers")
            : "↓ \(Formatters.speed(store.totalDownloadRate))   ↑ \(Formatters.speed(store.totalUploadRate))"
    }

    @ViewBuilder private var banner: some View {
        if let error = store.engineError {
            Banner(text: String(localized: "Grove could not start its download engine. \(error)"), icon: "exclamationmark.triangle")
        } else if store.isTrafficBlocked {
            Banner(text: String(localized: "\(store.settings.boundInterface) is offline. All traffic is stopped until it returns."), icon: "lock.shield")
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem {
            let items = store.selectedItems
            let canPause = items.contains { !$0.isPaused }
            Button {
                canPause ? store.pause(store.selection) : store.resume(store.selection)
            } label: {
                if canPause || items.isEmpty {
                    Label("Pause", systemImage: "pause")
                } else {
                    Label("Resume", systemImage: "play")
                }
            }
            .help(canPause || items.isEmpty ? Text("Pause the selected torrents") : Text("Resume the selected torrents"))
            .disabled(items.isEmpty || store.sidebar == .activity)
        }
        ToolbarItem {
            Button {
                showInspector = !inspectorShown.wrappedValue
                closedBySystem = false
            } label: { Label("Inspector", systemImage: "sidebar.trailing") }
                .help("Show or hide the inspector")
                .disabled(!hasRoomForInspector)
        }
        if !store.torrents.isEmpty {
            // On its own, not inside the glass group of the other buttons.
            if #available(macOS 26.0, *) {
                ToolbarSpacer(.fixed)
                ToolbarItem(placement: .primaryAction) { addButton }.sharedBackgroundVisibility(.hidden)
                ToolbarSpacer(.fixed)
            } else {
                ToolbarItem(placement: .primaryAction) { addButton }
            }
        }
    }

    private var addButton: some View {
        Button { store.openAddSheet() } label: {
            Label("Add", systemImage: "plus").labelStyle(.titleAndIcon)
        }
        .mainAction()
        .help("Add a torrent or magnet link")
    }
}

private struct Banner: View {
    let text: String
    let icon: String

    var body: some View {
        VStack(spacing: 0) {
            Label(text, systemImage: icon)
                .foregroundStyle(GroveColor.error)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            Divider()
        }
        .background(.background)
    }
}

struct SidebarView: View {
    @Environment(\.torrentStore) private var store

    var body: some View {
        @Bindable var store = store
        List(selection: $store.sidebar) {
            Section("Transfers") {
                ForEach(SidebarItem.transfers) { row($0, badge: store.count(for: $0)) }
            }
            if !store.categories.isEmpty {
                Section("Categories") {
                    ForEach(store.categories, id: \.self) { name in
                        row(.category(name), badge: store.count(for: .category(name)))
                            .dropDestination(for: String.self) { ids, _ in
                                store.setCategory(name, for: Set(ids))
                                return true
                            }
                    }
                }
            }
            Section("Grove") { row(.activity, badge: store.unreadProblems) }
        }
        .listStyle(.sidebar)
        .onChange(of: store.categories) { _, categories in
            if case .category(let name) = store.sidebar, !categories.contains(name) { store.sidebar = .all }
        }
    }

    private func row(_ item: SidebarItem, badge: Int) -> some View {
        Label(item.title, systemImage: item.systemImage).badge(badge).tag(item)
    }
}
