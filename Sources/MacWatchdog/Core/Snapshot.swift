import Foundation

/// One running process, measured over the last sampling interval.
struct ProcessUsage: Equatable {
    let pid: pid_t
    let path: String
    /// Percent of one CPU core, like Activity Monitor. Can exceed 100.
    let cpu: Double
    let memoryMB: Int
    /// Kernel start time, used to detect that a PID was reused. Nil for other users' processes.
    let startToken: UInt64?

    var name: String { (path as NSString).lastPathComponent }
}

/// All processes that belong to one .app bundle.
struct AppUsage: Equatable {
    let bundlePath: String
    var processes: [ProcessUsage]

    var name: String { ((bundlePath as NSString).lastPathComponent as NSString).deletingPathExtension }
    var cpu: Double { processes.reduce(0) { $0 + $1.cpu } }
    var memoryMB: Int { processes.reduce(0) { $0 + $1.memoryMB } }
    var isHeavy: Bool { cpu >= 10 || memoryMB >= 500 }
    var isActive: Bool { cpu >= 1 || memoryMB >= 100 }
}

struct SystemSnapshot {
    var load: Double
    var swapUsedGB: Double
    var swapTotalGB: Double
    var uptimeMinutes: Int
    /// Sorted by CPU, highest first.
    var apps: [AppUsage]
    /// Busy processes that do not belong to an app, sorted by CPU.
    var background: [ProcessUsage]
    var batteryPercent: Int?
    var thermalState: ProcessInfo.ThermalState

    var uptimeDays: Int { uptimeMinutes / 1440 }

    /// The three busiest apps by CPU plus the three largest by memory, without duplicates.
    var highUsage: [AppUsage] {
        let heavy = apps.filter(\.isHeavy)
        let byMemory = heavy.sorted { $0.memoryMB > $1.memoryMB }
        let picked = Set((heavy.prefix(3) + byMemory.prefix(3)).map(\.bundlePath))
        return heavy.filter { picked.contains($0.bundlePath) }
    }

    var otherApps: [AppUsage] {
        let shown = Set(highUsage.map(\.bundlePath))
        return apps.filter { $0.isActive && !shown.contains($0.bundlePath) }
    }

    /// The app most likely behind the current status: by memory when swap is the problem, else by CPU.
    func mainSuspect(cores: Int = ProcessInfo.processInfo.processorCount) -> AppUsage? {
        if load < Double(max(cores, 1)) && swapUsedGB > WatchdogStatus.redSwapGB {
            return apps.max { $0.memoryMB < $1.memoryMB }
        }
        return apps.first
    }
}

enum WatchdogStatus {
    case green, yellow, red

    static let redSwapGB = 15.0
    static let yellowSwapGB = 6.0

    var emoji: String {
        switch self {
        case .green: return "🟢"
        case .yellow: return "🟡"
        case .red: return "🔴"
        }
    }

    var label: String {
        switch self {
        case .green: return tr("normal")
        case .yellow: return tr("busy")
        case .red: return tr("overloaded")
        }
    }

    /// Load is judged per core: 1.0 per core is red, 0.5 is yellow.
    static func compute(load: Double, swapGB: Double,
                        cores: Int = ProcessInfo.processInfo.processorCount) -> WatchdogStatus {
        let perCore = load / Double(max(cores, 1))
        if swapGB > redSwapGB || perCore >= 1.0 { return .red }
        if swapGB > yellowSwapGB || perCore >= 0.5 { return .yellow }
        return .green
    }
}

/// Alerts once per red episode and never more often than the cooldown.
struct AlertPolicy {
    var cooldown: TimeInterval = 300
    private var lastAlert: Date?
    private var alertedThisEpisode = false

    init(cooldown: TimeInterval = 300) { self.cooldown = cooldown }

    mutating func shouldAlert(status: WatchdogStatus, now: Date = Date()) -> Bool {
        guard status == .red else {
            alertedThisEpisode = false
            return false
        }
        if alertedThisEpisode { return false }
        if let lastAlert, now.timeIntervalSince(lastAlert) < cooldown { return false }
        lastAlert = now
        alertedThisEpisode = true
        return true
    }
}
