import AppKit

// Renders Packaging/AppIcon.icns: a dark rounded square carrying the "M↓" Markdown mark.
// Run from the repository root:  swift Scripts/make-icon.swift

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconset = root.appendingPathComponent("build/AppIcon.iconset")
let output = root.appendingPathComponent("Packaging/AppIcon.icns")

try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func render(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = NSSize(width: pixels, height: pixels)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let size = CGFloat(pixels)
    let inset = size * 0.09
    let square = NSRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let radius = square.width * 0.2237
    let plate = NSBezierPath(roundedRect: square, xRadius: radius, yRadius: radius)

    NSGradient(
        starting: NSColor(calibratedRed: 0.20, green: 0.23, blue: 0.30, alpha: 1),
        ending: NSColor(calibratedRed: 0.07, green: 0.08, blue: 0.12, alpha: 1)
    )!.draw(in: plate, angle: -90)

    // The Markdown mark: a heavy M beside a down arrow, drawn as text in SF Pro.
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size * 0.50, weight: .heavy),
        .foregroundColor: NSColor.white,
        .paragraphStyle: paragraph,
        .kern: -size * 0.02,
    ]
    let mark = NSAttributedString(string: "M↓", attributes: attributes)
    let textSize = mark.size()
    let origin = NSPoint(x: (size - textSize.width) / 2, y: (size - textSize.height) / 2 + size * 0.015)
    mark.draw(at: origin)

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try! render(pixels: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try! render(pixels: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try! iconutil.run()
iconutil.waitUntilExit()
print(iconutil.terminationStatus == 0 ? "wrote \(output.path)" : "iconutil failed")
exit(iconutil.terminationStatus)
