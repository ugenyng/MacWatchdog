import Darwin
import Foundation
import IOKit.ps
import os

let log = Logger(subsystem: "io.github.ugenyng.MacWatchdog", category: "app")

/// Reads the state of the Mac. Call it from one background queue at a time.
final class SystemMonitor {
    private let sampler = ProcessSampler()

    func snapshot() -> SystemSnapshot {
        let (apps, background) = ProcessGrouper.group(sampler.sample())
        let swap = Self.swapGB()
        return SystemSnapshot(
            load: Self.loadAverage(),
            swapUsedGB: swap.used,
            swapTotalGB: swap.total,
            uptimeMinutes: Self.uptimeMinutes(),
            apps: apps,
            background: background,
            batteryPercent: Self.batteryPercent(),
            thermalState: ProcessInfo.processInfo.thermalState)
    }

    /// One-minute load average.
    static func loadAverage() -> Double {
        var values = [Double](repeating: 0, count: 1)
        return getloadavg(&values, 1) == 1 ? values[0] : 0
    }

    static func swapGB() -> (used: Double, total: Double) {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &usage, &size, nil, 0) == 0 else { return (0, 0) }
        let gigabyte = 1_073_741_824.0
        return (Double(usage.xsu_used) / gigabyte, Double(usage.xsu_total) / gigabyte)
    }

    static func uptimeMinutes() -> Int {
        var boot = timeval()
        var size = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.boottime", &boot, &size, nil, 0) == 0, boot.tv_sec > 0 else { return 0 }
        return max(0, Int(Date().timeIntervalSince1970) - boot.tv_sec) / 60
    }

    /// Nil on Macs without a battery.
    static func batteryPercent() -> Int? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let details = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  details[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = details[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = details[kIOPSMaxCapacityKey] as? Int, maximum > 0 else { continue }
            return current * 100 / maximum
        }
        return nil
    }
}
