import SwiftUI

struct IconRailView: View {
    @Environment(TorrentStore.self) private var store

    var body: some View {
        VStack(spacing: 14) {
            // Top brand glyph — padded cleanly below macOS traffic-light buttons
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    store.railSection = .transfers
                    store.sidebarFilter = .all
                }
            } label: {
                GroveLogoMark(size: 32)
            }
            .buttonStyle(.plain)
            .help("Grove")
            .padding(.top, 44)
            .padding(.bottom, 10)

            // Primary rail navigation icons
            ForEach(RailSection.allCases) { section in
                railButton(for: section)
            }

            Spacer(minLength: 0)

            // Bottom settings gear
            Button {
                store.showSettingsSheet = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(GroveColors.textSecondary)
                    .frame(width: 34, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.white.opacity(0.001))
                    )
            }
            .buttonStyle(.plain)
            .help("Settings (⌘,)")
            .padding(.bottom, 14)
        }
        .frame(width: 68)
        .background {
            ZStack {
                VisualEffectView(
                    material: store.settings.clearGlass ? .underWindowBackground : .hudWindow,
                    blendingMode: .behindWindow
                )
                Color.black.opacity(store.settings.clearGlass ? 0.04 : 0.28)
            }
        }
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(GroveColors.borderSoft)
                .frame(width: 1)
        }
    }

    @ViewBuilder
    private func railButton(for section: RailSection) -> some View {
        let isActive = store.railSection == section
        Button {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                store.railSection = section
                if section == .alerts {
                    store.markAlertsRead()
                }
            }
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: section.systemImage)
                    .font(.system(size: 15, weight: isActive ? .medium : .regular))
                    .foregroundStyle(isActive ? GroveColors.textPrimary : GroveColors.textSecondary)
                    .frame(width: 36, height: 36)
                    .background {
                        if isActive {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(Color.white.opacity(0.14))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                                )
                        }
                    }

                // Single small orange accent dot for unread alerts
                if section == .alerts && store.hasUnreadAlerts {
                    Circle()
                        .fill(GroveColors.accentOrange)
                        .frame(width: 6, height: 6)
                        .offset(x: -5, y: 5)
                }
            }
        }
        .buttonStyle(.plain)
        .help(section.title)
    }
}
