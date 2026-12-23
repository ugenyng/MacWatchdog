import Foundation

/// Sample data for `--demo`. Used for screenshots, so no real app names appear.
enum DemoData {
    static let load: [Double] = [1.9, 2.1, 2.0, 2.4, 2.2, 2.0, 2.3, 2.1, 1.9, 2.2, 2.0, 2.4, 2.9, 4.8, 7.2, 8.71]
    static let cores = 8

    static let snapshot = SystemSnapshot(
        load: 8.71, swapUsedGB: 1.2, swapTotalGB: 3, uptimeMinutes: 2 * 1440 + 95,
        apps: [
            app("Video Editor", cpu: 82, memoryMB: 1820, processes: 6),
            app("Browser", cpu: 15, memoryMB: 890, processes: 9),
            app("Notes", cpu: 7, memoryMB: 280, processes: 1),
            app("Calendar", cpu: 3, memoryMB: 150, processes: 1),
        ],
        background: [], batteryPercent: 76, thermalState: .nominal)

    private static func app(_ name: String, cpu: Double, memoryMB: Int, processes: Int) -> AppUsage {
        let bundle = "/Applications/\(name).app"
        // No start token: these can never match a real process.
        return AppUsage(bundlePath: bundle, processes: (0..<processes).map { index in
            ProcessUsage(pid: 0, path: "\(bundle)/Contents/MacOS/\(name)",
                         cpu: index == 0 ? cpu : 0, memoryMB: index == 0 ? memoryMB : 0, startToken: nil)
        })
    }
}
