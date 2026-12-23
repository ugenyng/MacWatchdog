import Cocoa

/// Small load graph for the menu bar and the menu header.
enum Sparkline {
    static func color(load: Double, cores: Int) -> NSColor {
        switch WatchdogStatus.compute(load: load, swapGB: 0, cores: cores) {
        case .green: return .systemGreen
        case .yellow: return .systemYellow
        case .red: return .systemRed
        }
    }

    /// The top of the graph is a load of 1.0 per core.
    static func points(samples: [Double], cores: Int, size: NSSize) -> [NSPoint] {
        guard samples.count >= 2 else { return [] }
        let step = (size.width - 3) / CGFloat(samples.count - 1)
        return samples.enumerated().map { index, value in
            let fraction = min(max(value / Double(max(cores, 1)), 0), 1)
            return NSPoint(x: 1 + CGFloat(index) * step, y: 1.5 + CGFloat(fraction) * (size.height - 3))
        }
    }

    static func image(samples: [Double], cores: Int, size: NSSize = NSSize(width: 28, height: 14)) -> NSImage? {
        let points = points(samples: samples, cores: cores, size: size)
        guard let first = points.first, let last = points.last, let load = samples.last else { return nil }
        let color = color(load: load, cores: cores)

        let image = NSImage(size: size, flipped: false) { _ in
            let line = NSBezierPath()
            line.lineWidth = 1.5
            line.lineJoinStyle = .round
            line.lineCapStyle = .round
            line.move(to: first)
            points.dropFirst().forEach { line.line(to: $0) }

            let area = line.copy() as! NSBezierPath
            area.line(to: NSPoint(x: last.x, y: 0))
            area.line(to: NSPoint(x: first.x, y: 0))
            area.close()
            color.withAlphaComponent(0.18).setFill()
            area.fill()

            color.setStroke()
            line.stroke()
            color.setFill()
            NSBezierPath(ovalIn: NSRect(x: last.x - 1.5, y: last.y - 1.5, width: 3, height: 3)).fill()
            return true
        }
        image.isTemplate = false
        return image
    }
}
