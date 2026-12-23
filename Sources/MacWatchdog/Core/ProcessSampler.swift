import Darwin
import Foundation

/// A raw line from `ps`: total CPU time used so far, not a percentage.
struct RawProcess: Equatable {
    let pid: pid_t
    let cpuSeconds: Double
    let residentMB: Int
    let path: String
}

/// Turns two readings of the process list into CPU percentages.
///
/// The `%cpu` column of `ps` is a slowly decaying average, so it lags behind
/// Activity Monitor. The difference in CPU time between two readings does not.
final class ProcessSampler {
    private var previous: [pid_t: Double] = [:]
    private var previousTime: TimeInterval?
    private let minimumInterval: TimeInterval = 1

    func sample() -> [ProcessUsage] {
        if previousTime == nil { _ = read() }
        if let previousTime {
            let elapsed = Self.now() - previousTime
            if elapsed < minimumInterval { Thread.sleep(forTimeInterval: minimumInterval - elapsed) }
        }
        return read()
    }

    private func read() -> [ProcessUsage] {
        let raw = Self.parse(Self.runPS())
        guard !raw.isEmpty else { return [] }
        let time = Self.now()
        let elapsed = previousTime.map { time - $0 }
        let usages = raw.map { process -> ProcessUsage in
            let info = Self.resourceInfo(process.pid)
            return ProcessUsage(
                pid: process.pid,
                path: process.path,
                cpu: Self.cpuPercent(now: process.cpuSeconds, before: previous[process.pid], elapsed: elapsed),
                memoryMB: info?.footprintMB ?? process.residentMB,
                startToken: info?.startToken)
        }
        previous = Dictionary(raw.map { ($0.pid, $0.cpuSeconds) }, uniquingKeysWith: { $1 })
        previousTime = time
        return usages
    }

    /// A process missing from the previous reading started since then, so all its CPU time counts.
    static func cpuPercent(now: Double, before: Double?, elapsed: TimeInterval?) -> Double {
        guard let elapsed, elapsed > 0 else { return 0 }
        let used = now - (before ?? 0)
        return max(0, used >= 0 ? used : now) / elapsed * 100
    }

    /// Uptime clock that stops during sleep, so waking the Mac does not skew the numbers.
    private static func now() -> TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// `ps` can read every user's processes, which the public APIs cannot do without root.
    private static func runPS() -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-Ao", "pid=,time=,rss=,comm="]
        // Fixed locale: a dot as the decimal separator and readable non-Latin app names.
        process.environment = ["LC_ALL": "en_US.UTF-8"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch {
            log.error("ps failed: \(error.localizedDescription, privacy: .public)")
            return ""
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    static func parse(_ output: String) -> [RawProcess] {
        output.split(separator: "\n").compactMap { line in
            let columns = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
            guard columns.count == 4,
                  let pid = pid_t(columns[0]),
                  let cpu = parseCPUTime(columns[1]),
                  let rss = Int(columns[2]) else { return nil }
            let path = columns[3].trimmingCharacters(in: .whitespaces)
            return RawProcess(pid: pid, cpuSeconds: cpu, residentMB: rss / 1024, path: path)
        }
    }

    /// Parses `594:04.55`, `1:02:03.45` and `2-01:02:03`.
    static func parseCPUTime(_ text: Substring) -> Double? {
        let dayParts = text.split(separator: "-")
        guard let clock = dayParts.last, dayParts.count <= 2 else { return nil }
        var seconds = 0.0
        for part in clock.split(separator: ":") {
            guard let value = Double(part) else { return nil }
            seconds = seconds * 60 + value
        }
        if dayParts.count == 2 {
            guard let days = Double(dayParts[0]) else { return nil }
            seconds += days * 86_400
        }
        return seconds
    }

    /// Physical footprint is the "Memory" column in Activity Monitor. Works for the current user's processes.
    static func resourceInfo(_ pid: pid_t) -> (footprintMB: Int, startToken: UInt64)? {
        var info = rusage_info_v2()
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V2, $0)
            }
        }
        guard result == 0 else { return nil }
        return (Int(info.ri_phys_footprint / 1_048_576), info.ri_proc_start_abstime)
    }
}
