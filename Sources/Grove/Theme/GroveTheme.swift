import SwiftUI
import AppKit

// MARK: - Palette

enum GroveColors {
    // Near-black workspace inspired by misty pine / charcoal
    static let canvas = Color(red: 0.047, green: 0.055, blue: 0.051)          // #0C0E0D
    static let canvasElevated = Color(red: 0.075, green: 0.086, blue: 0.080)  // #131614
    static let cardFill = Color.white.opacity(0.042)
    static let cardFillHover = Color.white.opacity(0.068)
    static let cardFillSelected = Color.white.opacity(0.095)

    // Borders
    static let borderSoft = Color.white.opacity(0.08)
    static let borderStrong = Color.white.opacity(0.14)
    static let divider = Color.white.opacity(0.07)

    // Sidebar glass tints
    static let railTint = Color(red: 0.07, green: 0.08, blue: 0.075)
    static let sidebarTint = Color(red: 0.09, green: 0.105, blue: 0.098)

    // Text
    static let textPrimary = Color(red: 0.945, green: 0.945, blue: 0.930)     // warm off-white
    static let textSecondary = Color(red: 0.67, green: 0.69, blue: 0.675)
    static let textMuted = Color(red: 0.48, green: 0.51, blue: 0.495)

    // Active pill (signature off-white pill with dark text)
    static let activePill = Color(red: 0.945, green: 0.940, blue: 0.922)
    static let activePillText = Color(red: 0.09, green: 0.10, blue: 0.095)

    // Forest / dusk status tones
    static let forest = Color(red: 0.45, green: 0.64, blue: 0.54)             // muted sage/pine green
    static let duskBlue = Color(red: 0.49, green: 0.61, blue: 0.69)           // muted slate blue
    static let mist = Color(red: 0.58, green: 0.62, blue: 0.60)
    static let amber = Color(red: 0.85, green: 0.64, blue: 0.42)

    // Single small orange accent
    static let accentOrange = Color(red: 0.93, green: 0.49, blue: 0.25)
    static let danger = Color(red: 0.84, green: 0.36, blue: 0.34)
}

enum GroveRadii {
    static let card: CGFloat = 14
    static let panel: CGFloat = 16
    static let pill: CGFloat = 11
    static let badge: CGFloat = 8
}

// MARK: - AppKit VisualEffectView Bridge

struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    var state: NSVisualEffectView.State = .active
    var emphasized: Bool = false

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        view.isEmphasized = emphasized
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = state
        nsView.isEmphasized = emphasized
    }
}

// MARK: - AppKit Window Configurator (transparent non-opaque window + minSize)

struct WindowGlassConfigurator: NSViewRepresentable {
    var minSize: NSSize = NSSize(width: 900, height: 580)

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window {
                configure(window)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            if let window = nsView.window {
                configure(window)
            }
        }
    }

    private func configure(_ window: NSWindow) {
        window.isOpaque = false
        window.backgroundColor = .clear
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.styleMask.insert(.fullSizeContentView)
        window.isMovableByWindowBackground = true
        window.minSize = minSize
        // Ensure SwiftUI hosting view doesn't paint an opaque background
        if let contentView = window.contentView {
            contentView.wantsLayer = true
            contentView.layer?.backgroundColor = NSColor.clear.cgColor
        }
    }
}

// MARK: - Soft Nature Backdrop

struct GroveBackdropView: View {
    var clearGlass: Bool
    var focusMode: Bool

    @State private var backdropImage: NSImage?

    var body: some View {
        ZStack {
            if let img = backdropImage {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFill()
                    .saturation(focusMode ? 0.55 : 0.88)
                    .brightness(focusMode ? -0.14 : -0.05)
                    .blur(radius: clearGlass ? 2 : 10)
            } else {
                // Atmospheric dusk-forest fallback gradient if image is not bundled
                LinearGradient(
                    colors: [
                        Color(red: 0.56, green: 0.60, blue: 0.58),
                        Color(red: 0.27, green: 0.33, blue: 0.31),
                        Color(red: 0.14, green: 0.18, blue: 0.16),
                        Color(red: 0.07, green: 0.09, blue: 0.08)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

            // Subtle dusk vignette so frosted sidebar glass stays calm and readable
            LinearGradient(
                colors: [
                    Color.black.opacity(clearGlass ? 0.12 : 0.26),
                    Color.black.opacity(clearGlass ? 0.22 : 0.42)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
        .onAppear {
            if backdropImage == nil {
                backdropImage = GroveResources.loadImage(named: "backdrop", ext: "png")
            }
        }
    }
}

enum GroveResources {
    static func loadImage(named name: String, ext: String) -> NSImage? {
        if let url = Bundle.main.url(forResource: name, withExtension: ext),
           let img = NSImage(contentsOf: url) {
            return img
        }
        // Fallback when running directly via `swift run` from project root
        let candidates = [
            "Resources/\(name).\(ext)",
            "../Resources/\(name).\(ext)"
        ]
        for path in candidates {
            if FileManager.default.fileExists(atPath: path),
               let img = NSImage(contentsOfFile: path) {
                return img
            }
        }
        return nil
    }
}

// MARK: - Grove Brand Glyph

struct GroveLogoMark: View {
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(GroveColors.activePill)
                .shadow(color: .black.opacity(0.22), radius: 6, y: 2)

            // Minimal three-tree Grove emblem
            HStack(alignment: .bottom, spacing: size * 0.08) {
                VStack(spacing: -size * 0.04) {
                    Capsule().fill(GroveColors.activePillText.opacity(0.65)).frame(width: size * 0.13, height: size * 0.24)
                    Rectangle().fill(GroveColors.activePillText.opacity(0.65)).frame(width: max(1.5, size * 0.03), height: size * 0.10)
                }
                VStack(spacing: -size * 0.04) {
                    Capsule().fill(GroveColors.activePillText).frame(width: size * 0.16, height: size * 0.34)
                    Rectangle().fill(GroveColors.activePillText).frame(width: max(1.5, size * 0.035), height: size * 0.11)
                }
                VStack(spacing: -size * 0.04) {
                    Capsule().fill(GroveColors.activePillText.opacity(0.65)).frame(width: size * 0.13, height: size * 0.27)
                    Rectangle().fill(GroveColors.activePillText.opacity(0.65)).frame(width: max(1.5, size * 0.03), height: size * 0.10)
                }
            }
            .offset(y: size * 0.03)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Reusable Glass Surface Modifier

struct FloatingGlassModifier: ViewModifier {
    var clearGlass: Bool
    var cornerRadius: CGFloat = GroveRadii.panel

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    VisualEffectView(
                        material: clearGlass ? .hudWindow : .popover,
                        blendingMode: .behindWindow
                    )
                    Color(red: 0.08, green: 0.095, blue: 0.09)
                        .opacity(clearGlass ? 0.24 : 0.62)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(GroveColors.borderStrong, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 28, x: 0, y: 14)
    }
}

extension View {
    func floatingGlass(clearGlass: Bool, cornerRadius: CGFloat = GroveRadii.panel) -> some View {
        modifier(FloatingGlassModifier(clearGlass: clearGlass, cornerRadius: cornerRadius))
    }
}

// MARK: - Custom Capsule Switch (inspired by reference)

struct GroveToggleSwitch: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.78)) {
                isOn.toggle()
            }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? GroveColors.forest.opacity(0.85) : Color.white.opacity(0.18))
                    .frame(width: 34, height: 19)
                    .overlay(
                        Capsule()
                            .strokeBorder(Color.white.opacity(isOn ? 0.18 : 0.12), lineWidth: 0.5)
                    )
                Circle()
                    .fill(GroveColors.activePill)
                    .frame(width: 15, height: 15)
                    .padding(2)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
            }
        }
        .buttonStyle(.plain)
    }
}
