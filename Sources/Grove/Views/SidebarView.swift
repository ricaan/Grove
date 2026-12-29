import SwiftUI

struct SidebarView: View {
    @Environment(TorrentStore.self) private var store

    var body: some View {
        @Bindable var store = store

        VStack(alignment: .leading, spacing: 0) {
            // Pill Search Field with ⌘K keycap hint
            Button {
                withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) {
                    store.showCommandPalette = true
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(GroveColors.textMuted)
                    Text("Search")
                        .font(.system(size: 13))
                        .foregroundStyle(GroveColors.textSecondary)
                    Spacer()
                    Text("⌘K")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(GroveColors.textSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.white.opacity(0.10))
                        )
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                        )
                )
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 14)
            .padding(.top, 44)

            // App Name Header
            HStack {
                Text("Grove")
                    .font(.system(size: 17, weight: .semibold, design: .default))
                    .foregroundStyle(GroveColors.textPrimary)
                Spacer()
                Button {
                    store.openAddSheet()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(GroveColors.textSecondary)
                        .frame(width: 24, height: 24)
                        .background(
                            Circle()
                                .fill(Color.white.opacity(0.08))
                        )
                }
                .buttonStyle(.plain)
                .help("Add Torrent or Magnet (⌘N)")
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 14)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    // Transfers Section
                    VStack(alignment: .leading, spacing: 3) {
                        sectionHeader("TRANSFERS")
                        sidebarRow(.all)
                        sidebarRow(.downloading)
                        sidebarRow(.seeding)
                        sidebarRow(.completed)
                        sidebarRow(.paused)
                    }

                    // Categories Section
                    if !store.categories.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            sectionHeader("CATEGORIES")
                            ForEach(store.categories, id: \.self) { category in
                                sidebarRow(.category(category))
                            }
                        }
                    }

                    // Quick Actions Section
                    VStack(alignment: .leading, spacing: 3) {
                        sectionHeader("TOOLS")
                        actionRow(title: "Create .torrent", systemImage: "doc.badge.plus") {
                            store.showCreateTorrentSheet = true
                        }
                        actionRow(title: "Alt Speed Limits", systemImage: "speedometer", isActive: store.settings.useAltSpeedLimits) {
                            store.toggleAltSpeedLimits()
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 16)
            }

            Spacer(minLength: 0)

            // Bottom Preferences Toggles (matching reference design)
            VStack(alignment: .leading, spacing: 10) {
                Divider()
                    .background(GroveColors.divider)
                    .padding(.horizontal, 4)

                sectionHeader("PREFERENCES")
                    .padding(.top, 2)

                HStack(spacing: 10) {
                    Image(systemName: "drop")
                        .font(.system(size: 13))
                        .foregroundStyle(GroveColors.textSecondary)
                        .frame(width: 18)
                    Text("Clear glass")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(GroveColors.textPrimary)
                    Spacer()
                    GroveToggleSwitch(isOn: $store.settings.clearGlass)
                }
                .padding(.horizontal, 6)

                HStack(spacing: 10) {
                    Image(systemName: "moon")
                        .font(.system(size: 13))
                        .foregroundStyle(GroveColors.textSecondary)
                        .frame(width: 18)
                    Text("Focus mode")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(GroveColors.textPrimary)
                    Spacer()
                    GroveToggleSwitch(isOn: $store.settings.focusMode)
                }
                .padding(.horizontal, 6)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 16)
        }
        .frame(width: 224)
        .background {
            ZStack {
                VisualEffectView(
                    material: store.settings.clearGlass ? .underWindowBackground : .sidebar,
                    blendingMode: .behindWindow
                )
                Color.black.opacity(store.settings.clearGlass ? 0.05 : 0.30)
            }
        }
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(GroveColors.borderSoft)
                .frame(width: 1)
        }
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .tracking(1.1)
            .foregroundStyle(GroveColors.textMuted)
            .padding(.horizontal, 8)
            .padding(.bottom, 4)
    }

    @ViewBuilder
    private func sidebarRow(_ filter: SidebarFilter) -> some View {
        let isSelected = store.railSection == .transfers && store.sidebarFilter == filter
        let count = store.count(for: filter)

        Button {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                store.railSection = .transfers
                store.sidebarFilter = filter
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: filter.systemImage)
                    .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? GroveColors.activePillText : GroveColors.textSecondary)
                    .frame(width: 18)

                Text(filter.title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? GroveColors.activePillText : GroveColors.textPrimary)
                    .lineLimit(1)

                Spacer()

                if isSelected {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(GroveColors.activePillText.opacity(0.65))
                } else if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(GroveColors.textSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(Color.white.opacity(0.11))
                        )
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: GroveRadii.pill, style: .continuous)
                        .fill(GroveColors.activePill)
                        .shadow(color: .black.opacity(0.22), radius: 8, y: 2)
                } else {
                    RoundedRectangle(cornerRadius: GroveRadii.pill, style: .continuous)
                        .fill(Color.white.opacity(0.001))
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func actionRow(title: String, systemImage: String, isActive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 13))
                    .foregroundStyle(isActive ? GroveColors.accentOrange : GroveColors.textSecondary)
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(isActive ? GroveColors.accentOrange : GroveColors.textPrimary)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
