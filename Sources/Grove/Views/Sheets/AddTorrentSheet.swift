import SwiftUI
import AppKit

struct AddTorrentSheet: View {
    @Environment(TorrentStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var inputText: String = ""
    @State private var savePath: String = ""
    @State private var category: String = ""
    @State private var sequential: Bool = false
    @State private var startPaused: Bool = false
    @State private var fetchMetadataFirst: Bool = true
    @State private var previewFiles: [TorrentFileEntry] = []
    @State private var errorMessage: String?
    @State private var isAdding: Bool = false

    private var isMagnet: Bool {
        inputText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("magnet:")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Add Torrent")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(GroveColors.textPrimary)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .foregroundStyle(GroveColors.textSecondary)
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("MAGNET LINK, URL, OR .TORRENT FILE")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.0)
                    .foregroundStyle(GroveColors.textMuted)
                HStack(spacing: 8) {
                    TextField("magnet:?xt=urn:btih:… or https://…", text: $inputText)
                        .textFieldStyle(.roundedBorder)
                    Button("Browse…") {
                        pickTorrentFile()
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("SAVE FOLDER")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.0)
                    .foregroundStyle(GroveColors.textMuted)
                HStack(spacing: 8) {
                    TextField("Folder path", text: $savePath)
                        .textFieldStyle(.roundedBorder)
                    Button("Choose…") {
                        pickSaveFolder()
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("CATEGORY (OPTIONAL)")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.0)
                    .foregroundStyle(GroveColors.textMuted)
                TextField("e.g. Linux ISOs", text: $category)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 240)
            }

            // Full-width checkboxes row so labels never truncate
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 22) {
                    Toggle("Sequential download", isOn: $sequential)
                        .fixedSize()
                    Toggle("Start paused", isOn: $startPaused)
                        .fixedSize()
                    Spacer()
                }
                if isMagnet {
                    Toggle("Pick files after metadata loads", isOn: $fetchMetadataFirst)
                        .fixedSize()
                }
            }
            .padding(.vertical, 2)

            VStack(alignment: .leading, spacing: 6) {
                Text("FILES TO DOWNLOAD")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.0)
                    .foregroundStyle(GroveColors.textMuted)

                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        if previewFiles.isEmpty {
                            Text(isMagnet
                                 ? "Magnet file lists appear after adding and fetching metadata."
                                 : "Choose a local .torrent file to inspect and select individual files before starting. Magnet file lists appear after adding.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(GroveColors.textMuted)
                                .padding(10)
                        } else {
                            ForEach($previewFiles) { $file in
                                HStack {
                                    Toggle(isOn: Binding(
                                        get: { file.priority != .skip },
                                        set: { file.priority = $0 ? .normal : .skip }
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
                }
                .frame(height: 110)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.04)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(GroveColors.borderSoft, lineWidth: 1))
            }

            if let errorMessage {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(GroveColors.accentOrange)
                    Text(errorMessage)
                        .font(.system(size: 11.5))
                        .foregroundStyle(GroveColors.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(GroveColors.danger.opacity(0.10)))
            }

            HStack {
                if store.engineConnected {
                    Text("libtorrent-rasterbar ready")
                        .font(.system(size: 11))
                        .foregroundStyle(GroveColors.forest)
                }
                Spacer()
                Button("Cancel") { dismiss() }
                Button(isAdding ? "Adding…" : "Add Transfer") {
                    submitAdd()
                }
                .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isAdding)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 540)
        .background(GroveColors.canvasElevated)
        .onAppear {
            savePath = store.settings.defaultSavePath
            if !store.pendingMagnetInput.isEmpty {
                inputText = store.pendingMagnetInput
            } else if let url = store.pendingTorrentFileURL {
                inputText = url.path
                inspectFile(at: url.path)
            }
        }
    }

    private func submitAdd() {
        let source = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        GroveLog.write("AddTransfer button clicked source=\(source.prefix(140)) isMagnet=\(isMagnet) fetchMetaFirst=\(fetchMetadataFirst) startPaused=\(startPaused)")
        isAdding = true
        errorMessage = nil
        Task {
            do {
                try await store.addTorrent(
                    source: source,
                    savePath: savePath,
                    category: category.isEmpty ? nil : category,
                    files: previewFiles,
                    sequential: sequential,
                    startPaused: startPaused,
                    metadataOnly: fetchMetadataFirst && isMagnet
                )
                dismiss()
            } catch {
                GroveLog.write("AddTransfer UI error shown: \(error.localizedDescription)")
                errorMessage = error.localizedDescription
                isAdding = false
            }
        }
    }

    private func inspectFile(at path: String) {
        errorMessage = nil
        do {
            let info = try LibtorrentEngine.inspectTorrentFile(path: path)
            previewFiles = info.files.map { f in
                TorrentFileEntry(id: f.id, path: f.path, size: f.size, downloaded: 0, priority: .normal)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func pickTorrentFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.init(filenameExtension: "torrent")].compactMap { $0 }
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            inputText = url.path
            inspectFile(at: url.path)
        }
    }

    private func pickSaveFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            savePath = url.path
        }
    }
}
