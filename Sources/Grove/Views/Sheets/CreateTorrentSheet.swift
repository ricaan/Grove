import SwiftUI

struct CreateTorrentSheet: View {
    @Environment(\.torrentStore) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var sourcePath = ""
    @State private var trackers = ""
    @State private var comment = ""
    @State private var isPrivate = false
    @State private var pieceSizeKB = 0
    @State private var isCreating = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Create Torrent").font(.title3.weight(.semibold))
            Form {
                LabeledContent("Content") {
                    HStack(spacing: 8) {
                        if sourcePath.isEmpty {
                            Text("A file or folder").foregroundStyle(GroveColor.textSecondary)
                        } else {
                            Text((sourcePath as NSString).lastPathComponent).lineLimit(1).truncationMode(.middle).help(sourcePath)
                        }
                        Button("Choose…", action: chooseSource)
                    }
                }
                TextField("Trackers", text: $trackers, prompt: Text("One address per line"), axis: .vertical)
                    .lineLimit(3...6)
                TextField("Comment", text: $comment, prompt: Text("Optional"))
                Picker("Piece size", selection: $pieceSizeKB) {
                    Text("Automatic").tag(0)
                    ForEach([256, 512, 1024, 2048, 4096], id: \.self) { size in
                        Text(verbatim: size < 1024 ? "\(size) KB" : "\(size / 1024) MB").tag(size)
                    }
                }
                Toggle("Private: only use these trackers", isOn: $isPrivate)
            }
            .formStyle(.columns)

            if let errorMessage { ErrorNote(message: errorMessage) }

            HStack {
                if isCreating { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Create…", action: create)
                    .keyboardShortcut(.defaultAction)
                    .mainAction()
                    .disabled(sourcePath.isEmpty || isCreating)
            }
        }
        .padding(20)
        .frame(width: 480)
    }

    private func chooseSource() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        if panel.runModal() == .OK, let url = panel.url { sourcePath = url.path }
    }

    private func create() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [Panels.torrentType]
        panel.nameFieldStringValue = "\((sourcePath as NSString).lastPathComponent).torrent"
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        isCreating = true
        errorMessage = nil
        let list = trackers.split(whereSeparator: { $0.isNewline || $0 == "," }).map { $0.trimmingCharacters(in: .whitespaces) }
        Task {
            do {
                try await LibtorrentEngine.createTorrent(
                    sourcePath: sourcePath,
                    outputPath: destination.path,
                    trackers: list.joined(separator: ","),
                    comment: comment,
                    isPrivate: isPrivate,
                    pieceSizeBytes: Int32(pieceSizeKB * 1024)
                )
                store.report(String(localized: "Torrent created"), destination.lastPathComponent)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isCreating = false
            }
        }
    }
}
