import AppKit
import CoreGraphics

let size = 1024
let colorSpace = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fatalError("Failed to create CGContext")
}

let rect = CGRect(x: 64, y: 64, width: 896, height: 896)
let radius: CGFloat = 200
let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

ctx.saveGState()
ctx.addPath(path)
ctx.clip()

// Deep slate-dusk gradient (distinct from Canopy)
let colors = [
    CGColor(red: 0.12, green: 0.17, blue: 0.16, alpha: 1.0),
    CGColor(red: 0.06, green: 0.09, blue: 0.09, alpha: 1.0),
    CGColor(red: 0.04, green: 0.05, blue: 0.055, alpha: 1.0)
] as CFArray
if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 0.55, 1.0]) {
    ctx.drawLinearGradient(
        gradient,
        start: CGPoint(x: 0, y: CGFloat(size)),
        end: CGPoint(x: CGFloat(size), y: 0),
        options: []
    )
}

// Soft inner rim highlight
ctx.addPath(path)
ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.13))
ctx.setLineWidth(6)
ctx.strokePath()

// Subtle radial dusk mist glow behind the grove emblem
if let glow = CGGradient(
    colorsSpace: colorSpace,
    colors: [
        CGColor(red: 0.45, green: 0.64, blue: 0.54, alpha: 0.24),
        CGColor(red: 0.45, green: 0.64, blue: 0.54, alpha: 0.0)
    ] as CFArray,
    locations: [0.0, 1.0]
) {
    ctx.drawRadialGradient(
        glow,
        startCenter: CGPoint(x: 512, y: 540),
        startRadius: 20,
        endCenter: CGPoint(x: 512, y: 540),
        endRadius: 360,
        options: []
    )
}

// Minimalist "Grove" emblem: three slender vertical tree pillars with rounded crowns
let offWhite = CGColor(red: 0.945, green: 0.940, blue: 0.922, alpha: 1.0)
let sageMist = CGColor(red: 0.52, green: 0.70, blue: 0.60, alpha: 0.92)

// Left shorter tree (oval crown + thin stem)
ctx.setFillColor(sageMist)
ctx.fillEllipse(in: CGRect(x: 248, y: 420, width: 140, height: 220))
ctx.fill(CGRect(x: 306, y: 268, width: 24, height: 180))

// Right medium tree
ctx.setFillColor(sageMist)
ctx.fillEllipse(in: CGRect(x: 636, y: 440, width: 140, height: 240))
ctx.fill(CGRect(x: 694, y: 268, width: 24, height: 190))

// Center taller hero tree (off-white)
ctx.setFillColor(offWhite)
ctx.fillEllipse(in: CGRect(x: 424, y: 455, width: 176, height: 310))
ctx.fill(CGRect(x: 499, y: 268, width: 26, height: 215))

// Ground horizon bar
let ground = CGPath(roundedRect: CGRect(x: 256, y: 244, width: 512, height: 28), cornerWidth: 14, cornerHeight: 14, transform: nil)
ctx.addPath(ground)
ctx.fillPath()

// Small warm orange accent dot (single dusk marker)
ctx.setFillColor(CGColor(red: 0.93, green: 0.49, blue: 0.25, alpha: 1.0))
ctx.fillEllipse(in: CGRect(x: 716, y: 716, width: 62, height: 62))

ctx.restoreGState()

guard let image = ctx.makeImage() else { fatalError("No image") }
let rep = NSBitmapImageRep(cgImage: image)
guard let pngData = rep.representation(using: .png, properties: [:]) else { fatalError("No PNG") }

let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon-1024.png"
try pngData.write(to: URL(fileURLWithPath: outPath))
print("Wrote Grove icon to \(outPath)")
