import SwiftUI

/// Anderss Design tokens. Everything not listed here uses system colors.
/// Each text color reaches 4.5:1 on the window background in both appearances.
enum GroveColor {
    /// Fill of the one main action per view. Text on it is always `onAccent`.
    static let accentFill = Color(red: 1, green: 0.478, blue: 0.349)
    static let onAccent = Color(red: 0.055, green: 0.059, blue: 0.067)

    static let textSecondary = dynamic(0x565E69, 0xB9BEC5)
    static let success = dynamic(0x1B6B3C, 0x5FD398)
    static let sharing = dynamic(0x4450B8, 0xA5AEF8)
    static let error = dynamic(0xA82A2A, 0xFF9C9C)
    static let track = dynamic(0xE5E7EB, 0x3A3F44)

    static func of(_ state: TorrentState) -> Color {
        switch state {
        case .downloading, .completed, .checking, .fetchingMetadata: return success
        case .seeding: return sharing
        case .paused, .queued: return textSecondary
        case .error: return error
        }
    }

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        func color(_ hex: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
        return Color(nsColor: NSColor(name: nil) { appearance in
            color(appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }
}

/// Tints content, except on a selected row, where the system picks a readable color.
private struct RowTint: ViewModifier {
    @Environment(\.backgroundProminence) private var prominence
    let color: Color

    func body(content: Content) -> some View {
        content.foregroundStyle(prominence == .increased ? AnyShapeStyle(.primary) : AnyShapeStyle(color))
    }
}

extension View {
    func rowTint(_ color: Color) -> some View { modifier(RowTint(color: color)) }

    /// The single coral button of a view.
    func mainAction() -> some View { buttonStyle(MainActionStyle()) }
}

/// Drawn here because the system's prominent style puts white text on the tint, which on
/// coral is only 2.6:1, and turns gray inside a toolbar.
private struct MainActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var controlSize

    func makeBody(configuration: Configuration) -> some View {
        let isLarge = controlSize == .large
        configuration.label
            .fontWeight(.semibold)
            .foregroundStyle(isEnabled ? AnyShapeStyle(GroveColor.onAccent) : AnyShapeStyle(.secondary))
            .padding(.horizontal, isLarge ? 16 : 12)
            .frame(minHeight: isLarge ? 32 : 26)
            .background(isEnabled ? AnyShapeStyle(GroveColor.accentFill) : AnyShapeStyle(.quaternary), in: .capsule)
            .brightness(configuration.isPressed ? -0.08 : 0)
            .contentShape(.capsule)
    }
}
