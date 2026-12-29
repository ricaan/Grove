import SwiftUI
import UniformTypeIdentifiers

struct MainShellView: View {
    @Environment(TorrentStore.self) private var store
    @State private var isDropTargeted = false

    var body: some View {
        @Bindable var store = store

        ZStack {
            // Main Layout: Frosted Icon Rail + Frosted Sidebar + Near-black Content Canvas
            // (No painted backdrop image — real .behindWindow glass shows apps/windows behind Grove)
            HStack(spacing: 0) {
                IconRailView()
                SidebarView()

                ZStack(alignment: .topTrailing) {
                    // Solid near-black main workspace (stays dark and crisp, zero ghosting)
                    GroveColors.canvas

                    if store.railSection == .transfers {
                        TorrentListView()
                    } else {
                        SecondarySectionView()
                    }

                    // Floating glass flyout quick-detail panel
                    if store.showFlyoutDetail, let selected = store.selectedTorrent, store.railSection == .transfers {
                        FlyoutDetailPanel(item: selected)
                            .padding(.top, 28)
                            .padding(.trailing, 20)
                            .transition(.asymmetric(
                                insertion: .move(edge: .trailing).combined(with: .opacity),
                                removal: .opacity
                            ))
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                .clipped()
            }
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .clipped()

            // Drag & drop overlay
            if isDropTargeted {
                ZStack {
                    Color.black.opacity(0.55).ignoresSafeArea()
                    VStack(spacing: 12) {
                        Image(systemName: "arrow.down.doc")
                            .font(.system(size: 38, weight: .light))
                            .foregroundStyle(GroveColors.activePill)
                        Text("Drop .torrent file or magnet link")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(GroveColors.textPrimary)
                    }
                    .padding(32)
                    .floatingGlass(clearGlass: true, cornerRadius: 20)
                }
            }

            // ⌘K Command Palette
            if store.showCommandPalette {
                CommandPaletteView()
                    .transition(.opacity)
            }
        }
        .background(WindowGlassConfigurator(minSize: NSSize(width: 900, height: 580)))
        .ignoresSafeArea(.container, edges: .top)
        .preferredColorScheme(.dark)
        .onDrop(of: [.fileURL, .url, .text], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers)
        }
        .sheet(isPresented: $store.showAddSheet) {
            AddTorrentSheet()
                .environment(store)
        }
        .sheet(isPresented: $store.showCreateTorrentSheet) {
            CreateTorrentSheet()
                .environment(store)
        }
        .sheet(isPresented: $store.showSettingsSheet) {
            SettingsView()
                .environment(store)
        }
        .sheet(isPresented: Binding(
            get: { store.awaitingFileSelectionTorrentID != nil },
            set: { if !$0 { store.awaitingFileSelectionTorrentID = nil } }
        )) {
            if let tid = store.awaitingFileSelectionTorrentID,
               let item = store.torrents.first(where: { $0.id == tid }) {
                MagnetFileSelectionSheet(item: item)
                    .environment(store)
            }
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    if let data = item as? Data,
                       let url = URL(dataRepresentation: data, relativeTo: nil) {
                        Task { @MainActor in
                            store.handleExternalURL(url)
                        }
                    }
                }
                return true
            }
            if provider.hasItemConformingToTypeIdentifier(UTType.text.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.text.identifier, options: nil) { item, _ in
                    if let str = item as? String, str.lowercased().hasPrefix("magnet:") {
                        Task { @MainActor in
                            store.openAddSheet(magnet: str)
                        }
                    }
                }
                return true
            }
        }
        return false
    }
}
