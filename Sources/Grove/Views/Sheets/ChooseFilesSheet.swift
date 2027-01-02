import SwiftUI

/// Shown when a magnet link has received its file list.
struct ChooseFilesSheet: View {
    @Environment(\.torrentStore) private var store
    let item: TorrentItem
    @State private var files: [TorrentFileEntry] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Choose files").font(.title3.weight(.semibold))
                Text(item.name).foregroundStyle(GroveColor.textSecondary).lineLimit(2)
            }
            FileChecklist(files: $files)
            HStack {
                Spacer()
                Button("Later", role: .cancel) { store.postponeFileChoice() }.keyboardShortcut(.cancelAction)
                Button("Start Download") {
                    store.chooseFiles(torrentID: item.id, priorities: files.map { Int32($0.priority.rawValue) })
                }
                .keyboardShortcut(.defaultAction)
                .mainAction()
                .disabled(files.allSatisfy { $0.priority == .skip })
            }
        }
        .padding(20)
        .frame(width: 500)
        .onAppear {
            files = item.files.map { file in
                var file = file
                file.priority = .normal
                return file
            }
        }
    }
}
