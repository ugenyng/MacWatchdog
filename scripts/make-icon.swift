// Turns docs/images/logo.svg into Resources/AppIcon.icns and docs/images/logo.png.
// Usage: swift scripts/make-icon.swift
import AppKit

let logo = NSImage(contentsOfFile: "docs/images/logo.svg")!

func bitmap(_ pixels: Int, draw: (CGFloat) -> Void) -> NSBitmapImageRep {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        .retagging(with: .sRGB)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSGraphicsContext.current!.imageInterpolation = .high
    draw(CGFloat(pixels))
    NSGraphicsContext.restoreGraphicsState()
    return bitmap
}

func writePNG(_ pixels: Int, _ path: String) throws {
    // AppKit leaves rough edges on the masked parts of an SVG, so draw it four times larger and scale it down.
    let large = bitmap(pixels * 4) { side in
        // The logo fills its canvas. A macOS icon needs a margin: a tile of 824 on a canvas of 1024.
        logo.draw(in: NSRect(x: 0, y: 0, width: side, height: side).insetBy(dx: side * 100 / 1024, dy: side * 100 / 1024))
    }
    let icon = bitmap(pixels) { side in large.draw(in: NSRect(x: 0, y: 0, width: side, height: side)) }
    try icon.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

let iconset = NSTemporaryDirectory() + "MacWatchdog.iconset"
try FileManager.default.createDirectory(atPath: iconset, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try writePNG(size, "\(iconset)/icon_\(size)x\(size).png")
    try writePNG(size * 2, "\(iconset)/icon_\(size)x\(size)@2x.png")
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset, "-o", "Resources/AppIcon.icns"]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fatalError("iconutil failed") }
try writePNG(512, "docs/images/logo.png")
