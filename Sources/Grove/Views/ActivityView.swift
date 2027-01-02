import SwiftUI

struct ActivityView: View {
    @Environment(\.torrentStore) private var store

    var body: some View {
        let uploaded = store.torrents.reduce(0) { $0 + $1.uploadedBytes }
        let downloaded = store.torrents.reduce(0) { $0 + $1.everDownloaded }
        List {
            Section("Torrents in your list") {
                InfoRow("Downloaded", Formatters.bytes(downloaded))
                InfoRow("Uploaded", Formatters.bytes(uploaded))
                InfoRow("Ratio", downloaded > 0 ? Formatters.ratio(Double(uploaded) / Double(downloaded)) : "—")
            }
            Section("Since you opened Grove") {
                if store.activity.isEmpty {
                    Text("Nothing yet").foregroundStyle(GroveColor.textSecondary)
                }
                ForEach(store.activity) { entry in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: entry.isProblem ? "exclamationmark.triangle" : "checkmark.circle")
                            .foregroundStyle(entry.isProblem ? GroveColor.error : GroveColor.success)
                            .accessibilityLabel(entry.isProblem ? Text("Problem") : Text("Information"))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.title).fontWeight(.medium)
                            Text(entry.detail).font(.subheadline).foregroundStyle(GroveColor.textSecondary).textSelection(.enabled)
                        }
                        Spacer()
                        Text(entry.timestamp, style: .time).font(.subheadline).foregroundStyle(GroveColor.textSecondary)
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .listStyle(.inset)
    }
}
