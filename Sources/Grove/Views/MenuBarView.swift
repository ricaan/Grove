import SwiftUI

struct MenuBarView: View {
    @Environment(\.torrentStore) private var store
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Grove").font(.headline)
                Spacer()
                Text("↓ \(Formatters.speed(store.totalDownloadRate))   ↑ \(Formatters.speed(store.totalUploadRate))")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(GroveColor.textSecondary)
            }
            Divider()
            if store.activeTorrents.isEmpty {
                Text("No active transfers").foregroundStyle(GroveColor.textSecondary)
            }
            ForEach(store.activeTorrents.prefix(4)) { item in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(item.name).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Text(item.state == .downloading ? Formatters.percent(item.progress) : item.state.label)
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(GroveColor.textSecondary)
                    }
                    TransferBar(progress: item.progress, color: GroveColor.of(item.state))
                }
                .accessibilityElement(children: .combine)
            }
            Divider()
            Toggle("Slow mode", isOn: Binding(get: { store.settings.useAltSpeedLimits }, set: { store.settings.useAltSpeedLimits = $0 }))
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(store.settings.scheduleAltLimits)
            HStack {
                Button("Pause All") { store.pauseAll() }
                Button("Resume All") { store.resumeAll() }
                Spacer()
                Button("Add…") { openMain(); store.openAddSheet() }
            }
            Divider()
            HStack {
                Button("Open Grove") { openMain() }
                Spacer()
                Button("Quit Grove") { NSApp.terminate(nil) }
            }
            .buttonStyle(.accessoryBar)
        }
        .padding(14)
        .frame(width: 320)
    }

    private func openMain() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}
