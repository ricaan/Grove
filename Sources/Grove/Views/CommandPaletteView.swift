import SwiftUI

struct CommandPaletteView: View {
    @Environment(TorrentStore.self) private var store
    @State private var query: String = ""
    @FocusState private var isFocused: Bool

    struct CommandAction: Identifiable {
        let id = UUID()
        let title: String
        let subtitle: String
        let icon: String
        let shortcut: String?
        let run: () -> Void
    }

    private var allActions: [CommandAction] {
        var actions: [CommandAction] = [
            CommandAction(title: "Add Torrent or Magnet…", subtitle: "Open file, paste magnet link, or URL", icon: "plus.circle", shortcut: "⌘N") {
                store.openAddSheet()
            },
            CommandAction(title: "Create .torrent File…", subtitle: "Package a local file or folder", icon: "doc.badge.plus", shortcut: nil) {
                store.showCreateTorrentSheet = true
            },
            CommandAction(title: "Pause All Transfers", subtitle: "Pause every active download and seed", icon: "pause.circle", shortcut: nil) {
                store.pauseAll()
            },
            CommandAction(title: "Resume All Transfers", subtitle: "Resume paused and stopped torrents", icon: "play.circle", shortcut: nil) {
                store.resumeAll()
            },
            CommandAction(
                title: store.settings.useAltSpeedLimits ? "Disable Alternate Speed Limits" : "Enable Alternate Speed Limits",
                subtitle: "Toggle throttled bandwidth schedule",
                icon: "speedometer",
                shortcut: nil
            ) {
                store.toggleAltSpeedLimits()
            },
            CommandAction(
                title: store.settings.clearGlass ? "Disable Clear Glass" : "Enable Clear Glass",
                subtitle: "Adjust sidebar frost transparency",
                icon: "drop",
                shortcut: nil
            ) {
                store.settings.clearGlass.toggle()
            },
            CommandAction(
                title: store.settings.focusMode ? "Disable Focus Mode" : "Enable Focus Mode",
                subtitle: "Hide secondary metrics and reduce motion",
                icon: "moon",
                shortcut: nil
            ) {
                store.settings.focusMode.toggle()
            },
            CommandAction(title: "Open Settings", subtitle: "Network, proxy, VPN binding, watch folder", icon: "gearshape", shortcut: "⌘,") {
                store.showSettingsSheet = true
            }
        ]

        // Include quick jump to torrents
        for item in store.torrents {
            actions.append(
                CommandAction(title: item.name, subtitle: "\(item.state.displayLabel) · \(Formatters.percent(item.progress))", icon: "arrow.down.circle", shortcut: nil) {
                    store.railSection = .transfers
                    store.sidebarFilter = .all
                    store.selectedTorrentID = item.id
                    store.showFlyoutDetail = true
                }
            )
        }
        return actions
    }

    private var filteredActions: [CommandAction] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return allActions }
        return allActions.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed)
                || $0.subtitle.localizedCaseInsensitiveContains(trimmed)
        }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture { dismiss() }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14))
                        .foregroundStyle(GroveColors.textSecondary)
                    TextField("Jump to torrent or run command…", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .foregroundStyle(GroveColors.textPrimary)
                        .focused($isFocused)
                        .onSubmit {
                            if let first = filteredActions.first {
                                first.run()
                                dismiss()
                            }
                        }
                    Button {
                        dismiss()
                    } label: {
                        Text("ESC")
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(GroveColors.textMuted)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)

                Divider().background(GroveColors.divider)

                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 3) {
                        ForEach(filteredActions) { action in
                            Button {
                                action.run()
                                dismiss()
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: action.icon)
                                        .font(.system(size: 13))
                                        .foregroundStyle(GroveColors.textSecondary)
                                        .frame(width: 20)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(action.title)
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundStyle(GroveColors.textPrimary)
                                            .lineLimit(1)
                                        Text(action.subtitle)
                                            .font(.system(size: 11))
                                            .foregroundStyle(GroveColors.textMuted)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    if let sc = action.shortcut {
                                        Text(sc)
                                            .font(.system(size: 10.5, weight: .medium, design: .rounded))
                                            .foregroundStyle(GroveColors.textSecondary)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.08)))
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                                .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.001)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(8)
                }
                .frame(maxHeight: 320)
            }
            .frame(width: 520)
            .floatingGlass(clearGlass: store.settings.clearGlass, cornerRadius: 16)
            .padding(.bottom, 80)
        }
        .onAppear {
            isFocused = true
        }
        .onExitCommand {
            dismiss()
        }
    }

    private func dismiss() {
        withAnimation(.easeOut(duration: 0.16)) {
            store.showCommandPalette = false
        }
    }
}
