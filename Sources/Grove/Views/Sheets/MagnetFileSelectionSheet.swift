import SwiftUI

struct MagnetFileSelectionSheet: View {
    @Environment(TorrentStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let item: TorrentItem

    @State private var selected: Set<Int> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Select Files to Download")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(GroveColors.textPrimary)
                    Text(item.name)
                        .font(.system(size: 11.5))
                        .foregroundStyle(GroveColors.textSecondary)
                        .lineLimit(1)
                }
                Spacer()
                Button("All") { selected = Set(item.files.map(\.id)) }
                Button("None") { selected.removeAll() }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(item.files) { file in
                        HStack {
                            Toggle(isOn: Binding(
                                get: { selected.contains(file.id) },
                                set: { isOn in
                                    if isOn { selected.insert(file.id) }
                                    else { selected.remove(file.id) }
                                }
                            )) {
                                Text(file.path)
                                    .font(.system(size: 12))
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text(Formatters.bytes(file.size))
                                .font(.system(size: 11))
                                .foregroundStyle(GroveColors.textMuted)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                    }
                }
            }
            .frame(height: 240)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(GroveColors.borderSoft, lineWidth: 1))

            HStack {
                Text("\(selected.count) of \(item.files.count) files selected")
                    .font(.system(size: 11.5))
                    .foregroundStyle(GroveColors.textMuted)
                Spacer()
                Button("Keep Paused") {
                    dismiss()
                }
                Button("Start Download") {
                    let prios = item.files.sorted(by: { $0.id < $1.id }).map { file -> Int32 in
                        selected.contains(file.id) ? 4 : 0
                    }
                    store.confirmMagnetFileSelection(torrentID: item.id, priorities: prios)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 500)
        .background(GroveColors.canvasElevated)
        .onAppear {
            selected = Set(item.files.map(\.id))
        }
    }
}
