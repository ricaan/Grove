// Renders Resources/Icon/*.svg into AppIcon.icns (before macOS 26) and the menu bar template.
// AppIcon.icon, the Icon Composer source for newer systems, is compiled by build_app.sh.
// Usage: swift scripts/generate_icon.swift   (from the project folder)
import AppKit

let resources = URL(fileURLWithPath: "Resources")
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("Grove-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func render(_ name: String, width: Int, height: Int, to url: URL) throws {
    guard let image = NSImage(contentsOf: resources.appendingPathComponent("Icon/\(name).svg")),
          let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let context = NSGraphicsContext(bitmapImageRep: rep)
    else { fatalError("Could not render \(name)") }
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    image.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
    context.flushGraphics()
    try rep.representation(using: .png, properties: [:])!.write(to: url)
}

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let suffix = scale == 2 ? "@2x" : ""
        try render(size <= 32 ? "icon-light-small" : "icon-light", width: pixels, height: pixels,
                   to: iconset.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
try render("menubar", width: 17, height: 16, to: resources.appendingPathComponent("MenuBarIcon.png"))
try render("menubar", width: 34, height: 32, to: resources.appendingPathComponent("MenuBarIcon@2x.png"))

let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", iconset.path, "-o", resources.appendingPathComponent("AppIcon.icns").path]
try tool.run()
tool.waitUntilExit()
precondition(tool.terminationStatus == 0, "iconutil failed")
