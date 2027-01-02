import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum Panels {
    static let torrentType = UTType(filenameExtension: "torrent") ?? .data

    @MainActor
    static func chooseFolder(startingAt path: String = "") -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        if !path.isEmpty { panel.directoryURL = URL(fileURLWithPath: path, isDirectory: true) }
        return panel.runModal() == .OK ? panel.url?.path : nil
    }

    @MainActor
    static func chooseTorrent() -> String? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [torrentType]
        return panel.runModal() == .OK ? panel.url?.path : nil
    }
}

/// Shows a folder by name and changes it with the system panel.
struct FolderField: View {
    let title: LocalizedStringKey
    @Binding var path: String

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                if path.isEmpty {
                    Text("Not chosen").foregroundStyle(GroveColor.textSecondary)
                } else {
                    Label(FileManager.default.displayName(atPath: path), systemImage: "folder")
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(path)
                }
                Button("Choose…") {
                    if let folder = Panels.chooseFolder(startingAt: path) { path = folder }
                }
            }
        }
    }
}

/// Saves when editing ends, not on every key, so a half-typed address is never used.
struct CommitField: View {
    let title: LocalizedStringKey
    let value: String
    var isSecure = false
    let commit: (String) -> Void
    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        Group {
            if isSecure { SecureField(title, text: $draft) } else { TextField(title, text: $draft) }
        }
        .focused($isFocused)
        .onAppear { draft = value }
        .onChange(of: value) { _, new in if !isFocused { draft = new } }
        .onSubmit { commit(draft) }
        .onChange(of: isFocused) { _, focused in if !focused { commit(draft) } }
        .onDisappear { if draft != value { commit(draft) } }
    }
}

/// "When done" menu. nil follows the general setting.
struct SeedRulePicker: View {
    let general: SeedRule
    @Binding var rule: SeedRule?

    private var action: Binding<SeedAction?> {
        Binding(
            get: { rule?.action },
            set: { rule = $0.map { SeedRule(action: $0, ratio: rule?.ratio ?? general.ratio, minutes: rule?.minutes ?? general.minutes) } }
        )
    }

    var body: some View {
        Picker("When done", selection: action) {
            Text("General Setting").tag(SeedAction?.none)
            Divider()
            ForEach(SeedAction.allCases) { Text($0.title).tag(SeedAction?.some($0)) }
        }
        if rule?.action == .ratio {
            RatioField(ratio: Binding(get: { rule?.ratio ?? general.ratio }, set: { rule?.ratio = $0 }))
        } else if rule?.action == .time {
            HoursField(minutes: Binding(get: { rule?.minutes ?? general.minutes }, set: { rule?.minutes = $0 }))
        }
    }
}

struct RatioField: View {
    @Binding var ratio: Double

    var body: some View {
        LabeledContent("Ratio") {
            HStack(spacing: 4) {
                TextField("Ratio", value: Binding(get: { ratio }, set: { ratio = min(max($0, 0.1), 100) }), format: .number.precision(.fractionLength(1)))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 56)
                Stepper("Ratio", value: $ratio, in: 0.1...100, step: 0.5).labelsHidden()
            }
        }
    }
}

struct HoursField: View {
    @Binding var minutes: Int

    private var hours: Binding<Int> {
        Binding(get: { max(1, minutes / 60) }, set: { minutes = min(max($0, 1), 8760) * 60 })
    }

    var body: some View {
        LabeledContent("Hours") {
            HStack(spacing: 4) {
                TextField("Hours", value: hours, format: .number)
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 56)
                Stepper("Hours", value: hours, in: 1...8760).labelsHidden()
            }
        }
    }
}

struct TransferBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.backgroundProminence) private var prominence
    let progress: Double
    let color: Color

    var body: some View {
        let isSelected = prominence == .increased
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(isSelected ? AnyShapeStyle(.primary.opacity(0.3)) : AnyShapeStyle(GroveColor.track))
                Capsule()
                    .fill(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(color))
                    .frame(width: geo.size.width * min(1, max(0, progress)))
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: progress)
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }
}

struct ErrorNote: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.triangle")
            .font(.callout)
            .foregroundStyle(GroveColor.error)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Label and value, with the value in full-contrast text instead of the system's light gray.
struct InfoRow: View {
    let title: LocalizedStringKey
    let value: String

    init(_ title: LocalizedStringKey, _ value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        LabeledContent(title) { Text(value).foregroundStyle(Color.primary).monospacedDigit() }
    }
}
