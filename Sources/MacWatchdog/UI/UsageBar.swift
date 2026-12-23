import Cocoa

/// The colored CPU bar at the start of every app row.
enum UsageBar {
    static let size = NSSize(width: 56, height: 10)

    static func color(cpu: Double) -> NSColor {
        if cpu >= 50 { return .systemRed }
        if cpu >= 20 { return .systemYellow }
        return .systemGreen
    }

    /// A full bar is 100% of one core.
    static func filledWidth(cpu: Double) -> CGFloat {
        max(2, size.width * CGFloat(min(max(cpu / 100, 0), 1)))
    }

    static func image(cpu: Double) -> NSImage {
        NSImage(size: size, flipped: false) { _ in
            NSColor.quaternaryLabelColor.setFill()
            NSBezierPath(roundedRect: NSRect(origin: .zero, size: size), xRadius: 2, yRadius: 2).fill()
            color(cpu: cpu).setFill()
            NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: filledWidth(cpu: cpu), height: size.height),
                         xRadius: 2, yRadius: 2).fill()
            return true
        }
    }
}
