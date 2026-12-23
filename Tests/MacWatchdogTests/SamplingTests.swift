import Foundation
import Testing
@testable import MacWatchdog

@Suite struct SamplingTests {
    @Test func parsesProcessLines() {
        let output = """
          411 594:04.55 106336 /System/Library/WindowServer
         5239   4:52.76 247504 /Applications/Brave Browser.app/Contents/MacOS/Brave Browser
          bad line
          77   0:00.10   2048 /Applications/Два  пробела.app/Contents/MacOS/x
        """
        let list = ProcessSampler.parse(output)
        #expect(list.map(\.pid) == [411, 5239, 77])
        #expect(abs(list[0].cpuSeconds - 35_644.55) < 0.001)
        #expect(list[1].path == "/Applications/Brave Browser.app/Contents/MacOS/Brave Browser")
        #expect(list[1].residentMB == 241)
        #expect(list[2].path == "/Applications/Два  пробела.app/Contents/MacOS/x")
    }

    @Test(arguments: [("0:01.50", 1.5), ("594:04.55", 35_644.55), ("1:02:03.5", 3723.5), ("2-01:00:00", 176_400)])
    func parsesCPUTime(text: String, seconds: Double) throws {
        #expect(abs(try #require(ProcessSampler.parseCPUTime(Substring(text))) - seconds) < 0.001)
    }

    @Test func rejectsBadCPUTime() { #expect(ProcessSampler.parseCPUTime("x:y") == nil) }

    @Test func cpuIsTheDifferenceBetweenReadings() {
        #expect(ProcessSampler.cpuPercent(now: 15, before: 10, elapsed: 10) == 50)
        #expect(ProcessSampler.cpuPercent(now: 30, before: 10, elapsed: 10) == 200)
        #expect(ProcessSampler.cpuPercent(now: 2, before: nil, elapsed: 10) == 20)
        #expect(ProcessSampler.cpuPercent(now: 1, before: 900, elapsed: 10) == 10)
        #expect(ProcessSampler.cpuPercent(now: 500, before: nil, elapsed: nil) == 0)
    }

    /// Checks real numbers: a process that spins must read close to 100% of one core.
    @Test func measuresABusyProcess() throws {
        let busy = Process()
        busy.executableURL = URL(fileURLWithPath: "/usr/bin/yes")
        busy.standardOutput = FileHandle.nullDevice
        try busy.run()
        defer { busy.terminate() }
        let sampler = ProcessSampler()
        _ = sampler.sample()
        Thread.sleep(forTimeInterval: 2)
        let usage = try #require(sampler.sample().first { $0.pid == busy.processIdentifier })
        #expect(usage.cpu > 40 && usage.cpu < 115)
        #expect(usage.startToken != nil)
    }
}

@Suite struct GroupingTests {
    private func process(_ pid: pid_t, _ path: String, cpu: Double = 1, memory: Int = 10) -> ProcessUsage {
        ProcessUsage(pid: pid, path: path, cpu: cpu, memoryMB: memory, startToken: nil)
    }

    @Test(arguments: [
        ("/Applications/Telegram.app/Contents/MacOS/Telegram", "/Applications/Telegram.app"),
        ("/Applications/A.app/Contents/Frameworks/A Helper.app/Contents/MacOS/A Helper", "/Applications/A.app"),
        ("/System/Applications/Utilities/Terminal.app/Contents/MacOS/Terminal", "/System/Applications/Utilities/Terminal.app"),
        ("/Users/me/Library/Application Support/chat/Chat.app/Contents/MacOS/Chat", "/Users/me/Library/Application Support/chat/Chat.app"),
    ])
    func findsTheOuterApp(path: String, bundle: String) {
        #expect(ProcessGrouper.appBundlePath(path) == bundle)
    }

    @Test(arguments: [
        "/usr/bin/yes", "/System/Library/CoreServices/Dock.app/Contents/MacOS/Dock",
        "/opt/homebrew/Cellar/python/3/Frameworks/Python.framework/Versions/3/Resources/Python.app/Contents/MacOS/Python",
        "/Users/me/notes.application/run",
    ])
    func ignoresPathsThatAreNotApps(path: String) { #expect(ProcessGrouper.appBundlePath(path) == nil) }

    @Test func sumsProcessesOfOneApp() {
        let (apps, background) = ProcessGrouper.group([
            process(10, "/Applications/A.app/Contents/MacOS/A", cpu: 5, memory: 100),
            process(11, "/Applications/A.app/Contents/Helpers/H.app/Contents/MacOS/H", cpu: 20, memory: 300),
            process(12, "/Applications/B.app/Contents/MacOS/B", cpu: 9),
            process(13, "/usr/local/bin/render", cpu: 90),
            process(14, "/usr/local/bin/idle", cpu: 3),
            process(15, "/System/Library/WindowServer", cpu: 90),
            process(16, "/Applications/Self.app/Contents/MacOS/Self", cpu: 90),
        ], excluding: 16)
        #expect(apps.map(\.name) == ["A", "B"])
        #expect(apps[0].cpu == 25 && apps[0].memoryMB == 400 && apps[0].processes.count == 2)
        #expect(background.map(\.name) == ["render"])
    }

    @Test func sameNameInDifferentFoldersStaysSeparate() {
        let (apps, _) = ProcessGrouper.group([
            process(10, "/Applications/A.app/Contents/MacOS/A"), process(11, "/Users/me/Applications/A.app/Contents/MacOS/A"),
        ], excluding: 1)
        #expect(apps.count == 2)
    }
}
