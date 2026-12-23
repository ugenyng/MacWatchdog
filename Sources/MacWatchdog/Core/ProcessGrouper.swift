import Foundation

enum ProcessGrouper {
    /// macOS housekeeping that is often busy and that nobody should stop by hand.
    static let systemNoise: Set<String> = [
        "WindowServer", "kernel_task", "launchd", "logd", "opendirectoryd",
        "bluetoothd", "sharingd", "airportd", "corebrightnessd", "configd",
        "mds", "mds_stores", "mdworker_shared", "mdworker", "securityd",
        "rapportd", "nearbyd", "wifid", "coreaudiod", "thermalmonitord",
        "distnoted", "searchpartyd", "locationd", "iconservicesd",
        "useractivityd", "cloudd", "nsurlsessiond", "absd", "appleeventsd",
        "diagnosticsd", "symptomsd", "powerd", "systemstats", "fontservicesd",
        "runningboardd", "usermanagerd", "loginwindow", "Finder", "Dock",
        "ControlCenter", "SystemUIServer",
    ]

    /// Places where a nested .app is part of a tool or of macOS, not an app the user opened.
    private static let toolPrefixes = ["/System/Library/", "/Library/Apple/", "/Library/Developer/", "/usr/", "/opt/"]

    /// The outermost .app that contains the executable, or nil when it is not a regular app.
    static func appBundlePath(_ path: String) -> String? {
        guard let end = path.range(of: ".app/") else { return nil }
        let bundle = String(path[..<end.lowerBound]) + ".app"
        if bundle.contains(".framework/") || toolPrefixes.contains(where: bundle.hasPrefix) { return nil }
        return bundle
    }

    static func group(_ processes: [ProcessUsage], excluding ownPID: pid_t = getpid())
        -> (apps: [AppUsage], background: [ProcessUsage]) {
        var apps: [String: AppUsage] = [:]
        var background: [ProcessUsage] = []
        for process in processes where process.pid != ownPID {
            if let bundle = appBundlePath(process.path) {
                apps[bundle, default: AppUsage(bundlePath: bundle, processes: [])].processes.append(process)
            } else if process.cpu >= 50 && !systemNoise.contains(process.name) {
                background.append(process)
            }
        }
        return (apps.values.sorted { ($0.cpu, $0.memoryMB) > ($1.cpu, $1.memoryMB) },
                background.sorted { $0.cpu > $1.cpu })
    }
}
