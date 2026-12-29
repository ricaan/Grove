import SwiftUI
import AppKit

struct CreateTorrentSheet: View {
    @Environment(TorrentStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var sourcePath: String = ""
    @State private var trackersText: String = "udp://tracker.opentrackr.org:1337/announce"
    @State private var comment: String = ""
    @State private var isPrivate: Bool = false
    @State private var pieceSizeKB: Int = 512
    @State private var isCreating: Bool = false
    @State private var statusMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Create .torrent File")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(GroveColors.textPrimary)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").foregroundStyle(GroveColors.textSecondary)
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("SOURCE FILE OR FOLDER")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.0)
                    .foregroundStyle(GroveColors.textMuted)
                HStack {
                    TextField("Select a file or folder…", text: $sourcePath)
                        .textFieldStyle(.roundedBorder)
                    Button("Choose…") {
                        let panel = NSOpenPanel()
                        panel.canChooseFiles = true
                        panel.canChooseDirectories = true
                        if panel.runModal() == .OK, let url = panel.url {
                            sourcePath = url.path
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("TRACKERS (ONE PER LINE)")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.0)
                    .foregroundStyle(GroveColors.textMuted)
                TextEditor(text: $trackersText)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(height: 80)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.05)))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(GroveColors.borderSoft, lineWidth: 1))
            }

            HStack(spacing: 16) {
                Picker("Piece size", selection: $pieceSizeKB) {
                    Text("Auto").tag(0)
                    Text("256 KB").tag(256)
                    Text("512 KB").tag(512)
                    Text("1 MB").tag(1024)
                    Text("2 MB").tag(2048)
                    Text("4 MB").tag(4096)
                }
                .frame(width: 190)

                Toggle("Private torrent", isOn: $isPrivate)
                Spacer()
            }

            TextField("Optional comment", text: $comment)
                .textFieldStyle(.roundedBorder)

            if let statusMessage {
                Text(statusMessage)
                    .font(.system(size: 11.5))
                    .foregroundStyle(GroveColors.accentOrange)
            }

            HStack {
                Text("Powered by libtorrent create_torrent")
                    .font(.system(size: 11))
                    .foregroundStyle(GroveColors.forest)
                Spacer()
                Button("Close") { dismiss() }
                Button(isCreating ? "Creating…" : "Create…") {
                    createFile()
                }
                .disabled(sourcePath.isEmpty || isCreating)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 480)
        .background(GroveColors.canvasElevated)
    }

    private func createFile() {
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.init(filenameExtension: "torrent")].compactMap { $0 }
        let baseName = (sourcePath as NSString).lastPathComponent
        savePanel.nameFieldStringValue = "\(baseName).torrent"
        guard savePanel.runModal() == .OK, let destURL = savePanel.url else { return }

        isCreating = true
        statusMessage = nil
        Task {
            do {
                try await LibtorrentEngine.createTorrent(
                    sourcePath: sourcePath,
                    outputPath: destURL.path,
                    trackers: trackersText,
                    comment: comment,
                    isPrivate: isPrivate,
                    pieceSizeBytes: Int32(pieceSizeKB * 1024)
                )
                store.alerts.insert(
                    AlertNotificationItem(
                        timestamp: Date(),
                        title: "Created .torrent file",
                        detail: destURL.lastPathComponent,
                        isImportant: false
                    ),
                    at: 0
                )
                dismiss()
            } catch {
                statusMessage = error.localizedDescription
                isCreating = false
            }
        }
    }
}
