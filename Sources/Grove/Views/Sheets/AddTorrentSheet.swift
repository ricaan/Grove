import SwiftUI

struct AddTorrentSheet: View {
    @Environment(\.torrentStore) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var source = ""
    @State private var savePath = ""
    @State private var category = ""
    @State private var rule: SeedRule?
    @State private var chooseFilesLater = true
    @State private var sequential = false
    @State private var startPaused = false
    @State private var showAdvanced = false
    @State private var files: [TorrentFileEntry] = []
    @State private var errorMessage: String?
    @State private var isAdding = false

    private var trimmed: String { source.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isMagnet: Bool { trimmed.lowercased().hasPrefix("magnet:") }
    private var nothingChosen: Bool { !files.isEmpty && files.allSatisfy { $0.priority == .skip } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add Torrent").font(.title3.weight(.semibold))
            Form {
                HStack(spacing: 8) {
                    TextField("Source", text: $source, prompt: Text("Magnet link, web address or file"))
                    Button("Choose…") { if let path = Panels.chooseTorrent() { source = path } }
                }
                FolderField(title: "Save to", path: $savePath)
                HStack(spacing: 8) {
                    TextField("Category", text: $category, prompt: Text("Optional"))
                    if !store.categories.isEmpty {
                        Menu("Use an existing category", systemImage: "chevron.down") {
                            ForEach(store.categories, id: \.self) { name in Button(name) { category = name } }
                        }
                        .labelStyle(.iconOnly)
                        .menuIndicator(.hidden)
                        .fixedSize()
                    }
                }
                SeedRulePicker(general: store.settings.generalSeedRule, rule: $rule)
                if isMagnet { Toggle("Choose files before downloading", isOn: $chooseFilesLater) }
            }
            .formStyle(.columns)

            if !files.isEmpty { FileChecklist(files: $files) }

            DisclosureGroup("More options", isExpanded: $showAdvanced) {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Download in order", isOn: $sequential)
                    Toggle("Add without starting", isOn: $startPaused)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
            }

            if let errorMessage { ErrorNote(message: errorMessage) }

            HStack {
                if isAdding { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Start Download", action: add)
                    .keyboardShortcut(.defaultAction)
                    .mainAction()
                    .disabled(trimmed.isEmpty || isAdding || nothingChosen)
            }
        }
        .padding(20)
        .frame(width: 500)
        .onAppear {
            savePath = store.settings.defaultSavePath
            source = store.pendingSource
        }
        .onChange(of: source, initial: true) { inspect() }
    }

    private func inspect() {
        files = []
        errorMessage = nil
        guard trimmed.hasPrefix("/"), trimmed.lowercased().hasSuffix(".torrent") else { return }
        do {
            files = try LibtorrentEngine.inspectTorrentFile(path: trimmed).files.map {
                TorrentFileEntry(id: $0.id, path: $0.path, size: $0.size, downloaded: 0, priority: .normal)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func add() {
        isAdding = true
        errorMessage = nil
        let request = TorrentStore.AddRequest(
            source: trimmed,
            savePath: savePath,
            category: category.trimmingCharacters(in: .whitespaces),
            priorities: files.map { Int32($0.priority.rawValue) },
            sequential: sequential,
            startPaused: startPaused,
            chooseFilesLater: isMagnet && chooseFilesLater,
            seedRule: rule
        )
        Task {
            do {
                try await store.add(request)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isAdding = false
            }
        }
    }
}

struct FileChecklist: View {
    @Binding var files: [TorrentFileEntry]

    private var chosen: [TorrentFileEntry] { files.filter { $0.priority != .skip } }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Files: \(chosen.count) of \(files.count), \(Formatters.bytes(chosen.reduce(0) { $0 + $1.size }))")
                    .foregroundStyle(GroveColor.textSecondary)
                Spacer()
                if files.count > 1 {
                    Button("Select All") { setAll(.normal) }
                    Button("None") { setAll(.skip) }
                }
            }
            .controlSize(.small)
            List($files) { $file in
                HStack {
                    Toggle(isOn: Binding(get: { file.priority != .skip }, set: { file.priority = $0 ? .normal : .skip })) {
                        Text(file.path).lineLimit(1).truncationMode(.middle).help(file.path)
                    }
                    Spacer()
                    Text(Formatters.bytes(file.size)).monospacedDigit().foregroundStyle(GroveColor.textSecondary)
                }
            }
            .listStyle(.bordered)
            .frame(height: min(220, CGFloat(files.count) * 28 + 12))
        }
    }

    private func setAll(_ priority: FilePriority) {
        for index in files.indices { files[index].priority = priority }
    }
}
