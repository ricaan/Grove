import SwiftUI
import AppKit

struct MenuBarPopoverView: View {
    @Environment(TorrentStore.self) private var store
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 10) {
                GroveLogoMark(size: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Grove")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(GroveColors.textPrimary)
                    Text(store.engineConnected ? "Engine active" : "Sample preview")
                        .font(.system(size: 10.5))
                        .foregroundStyle(store.engineConnected ? GroveColors.forest : GroveColors.accentOrange)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Label(Formatters.speed(store.totalDownloadRate), systemImage: "arrow.down")
                        .foregroundStyle(GroveColors.forest)
                    Label(Formatters.speed(store.totalUploadRate), systemImage: "arrow.up")
                        .foregroundStyle(GroveColors.duskBlue)
                }
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
            }

            Divider().background(GroveColors.divider)

            // Active torrents
            if store.activeTorrents.isEmpty {
                Text("No active transfers")
                    .font(.system(size: 12))
                    .foregroundStyle(GroveColors.textMuted)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 10)
            } else {
                VStack(spacing: 8) {
                    ForEach(store.activeTorrents.prefix(4)) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(item.name)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(GroveColors.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text(Formatters.percent(item.progress))
                                    .font(.system(size: 10.5, design: .rounded))
                                    .foregroundStyle(GroveColors.textSecondary)
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.white.opacity(0.10)).frame(height: 3)
                                    Capsule()
                                        .fill(item.state == .seeding ? GroveColors.duskBlue : GroveColors.forest)
                                        .frame(width: max(3, geo.size.width * item.progress), height: 3)
                                }
                            }.frame(height: 3)
                        }
                    }
                }
            }

            Divider().background(GroveColors.divider)

            // Quick Actions Grid
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                popoverButton("Add Magnet", icon: "link") {
                    openMainWindow()
                    store.openAddSheet()
                }
                popoverButton(store.settings.useAltSpeedLimits ? "Limits: Alt" : "Limits: Normal", icon: "speedometer", highlight: store.settings.useAltSpeedLimits) {
                    store.toggleAltSpeedLimits()
                }
                popoverButton("Pause All", icon: "pause.fill") {
                    store.pauseAll()
                }
                popoverButton("Resume All", icon: "play.fill") {
                    store.resumeAll()
                }
            }

            Divider().background(GroveColors.divider)

            HStack {
                Button("Open Grove") {
                    openMainWindow()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(GroveColors.textPrimary)

                Spacer()

                Button("Quit") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(GroveColors.textSecondary)
            }
        }
        .padding(14)
        .frame(width: 300)
        .background(GroveColors.canvasElevated)
    }

    private func openMainWindow() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }

    private func popoverButton(_ title: String, icon: String, highlight: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11))
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(highlight ? GroveColors.accentOrange : GroveColors.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(highlight ? GroveColors.accentOrange.opacity(0.16) : Color.white.opacity(0.07))
            )
        }
        .buttonStyle(.plain)
    }
}
