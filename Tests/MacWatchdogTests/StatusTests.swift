import AppKit
import Testing
@testable import MacWatchdog

private func app(_ name: String, cpu: Double, memory: Int) -> AppUsage {
    let bundle = "/Applications/\(name).app"
    return AppUsage(bundlePath: bundle, processes: [
        ProcessUsage(pid: 99, path: bundle + "/Contents/MacOS/\(name)", cpu: cpu, memoryMB: memory, startToken: nil)])
}

private func snapshot(load: Double = 1, swap: Double = 0, minutes: Int = 60, apps: [AppUsage] = []) -> SystemSnapshot {
    SystemSnapshot(load: load, swapUsedGB: swap, swapTotalGB: 20, uptimeMinutes: minutes, apps: apps,
                   background: [], batteryPercent: nil, thermalState: .nominal)
}

@Suite struct StatusTests {
    @Test func thresholdsArePerCore() {
        #expect(WatchdogStatus.compute(load: 3.9, swapGB: 0, cores: 8) == .green)
        #expect(WatchdogStatus.compute(load: 4, swapGB: 0, cores: 8) == .yellow)
        #expect(WatchdogStatus.compute(load: 8, swapGB: 0, cores: 8) == .red)
        #expect(WatchdogStatus.compute(load: 0, swapGB: 7, cores: 8) == .yellow)
        #expect(WatchdogStatus.compute(load: 0, swapGB: 16, cores: 8) == .red)
    }

    @Test func alertsOncePerEpisodeWithCooldown() {
        var policy = AlertPolicy(cooldown: 300)
        let start = Date(timeIntervalSince1970: 0)
        func at(_ seconds: Double, _ status: WatchdogStatus) -> Bool {
            policy.shouldAlert(status: status, now: start.addingTimeInterval(seconds))
        }
        #expect(at(0, .yellow) == false)
        #expect(at(10, .red) == true)
        #expect(at(20, .red) == false)
        #expect(at(400, .red) == false)     // still the same episode
        #expect(at(410, .green) == false)
        #expect(at(420, .red) == true)
        #expect(at(430, .green) == false)
        #expect(at(440, .red) == false)     // too soon after the last alert
        #expect(at(721, .red) == true)      // still red when the cooldown ends
    }

    @Test func highUsageKeepsTheLargestAppByMemory() {
        let apps = [app("A", cpu: 90, memory: 10), app("B", cpu: 80, memory: 10), app("C", cpu: 70, memory: 10),
                    app("D", cpu: 60, memory: 10), app("Big", cpu: 0, memory: 9000), app("Idle", cpu: 0, memory: 5)]
        let snap = snapshot(apps: apps)
        #expect(snap.highUsage.map(\.name).contains("Big"))
        #expect(Set(snap.highUsage.map(\.name)).union(snap.otherApps.map(\.name)) == ["A", "B", "C", "D", "Big"])
    }

    @Test func suspectDependsOnTheProblem() {
        let apps = [app("Busy", cpu: 90, memory: 100), app("Big", cpu: 1, memory: 9000)]
        #expect(snapshot(load: 12, apps: apps).mainSuspect(cores: 8)?.name == "Busy")
        #expect(snapshot(load: 1, swap: 18, apps: apps).mainSuspect(cores: 8)?.name == "Big")
    }

    @Test func historyIsLimited() {
        var history = LoadHistory(capacity: 3)
        (1...5).forEach { history.push(Double($0)) }
        #expect(history.samples == [3, 4, 5])
    }

    @Test func graphStaysInsideItsFrame() {
        let size = NSSize(width: 28, height: 14)
        let points = Sparkline.points(samples: [0, 4, 100], cores: 8, size: size)
        #expect(points.allSatisfy { NSRect(origin: .zero, size: size).contains($0) })
        #expect(points[0].y < points[1].y && points[1].y < points[2].y)
        #expect(Sparkline.image(samples: [1], cores: 8) == nil)
    }

    @Test func barIsProportional() {
        #expect(UsageBar.filledWidth(cpu: 50) == UsageBar.size.width / 2)
        #expect(UsageBar.filledWidth(cpu: 400) == UsageBar.size.width)
    }
}

@Suite struct SafetyTests {
    @Test func aReusedPIDIsNeverStopped() throws {
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = ["30"]
        try child.run()
        defer { child.terminate() }
        let token = try #require(ProcessSampler.resourceInfo(child.processIdentifier)?.startToken)
        func usage(_ token: UInt64?) -> ProcessUsage {
            ProcessUsage(pid: child.processIdentifier, path: "/bin/sleep", cpu: 0, memoryMB: 1, startToken: token)
        }
        #expect(ProcessTerminator.stop(usage(token + 1)) == false)
        #expect(ProcessTerminator.stop(usage(nil)) == false)
        #expect(child.isRunning)
        #expect(ProcessTerminator.stop(usage(token)) == true)
        child.waitUntilExit()
        #expect(child.terminationReason == .uncaughtSignal)
    }

    @Test func notificationTextIsNeverCode() {
        let name = "\" & (do shell script \"id\") & \" $(id) `id` '"
        let arguments = Notifier.arguments(title: "Title", body: name)
        #expect(arguments.filter { $0.contains(name) } == [name])
        #expect(Array(arguments.suffix(2)) == [name, "Title"])
    }

    @Test func demoDataCanNeverStopAnything() {
        for app in DemoData.snapshot.apps {
            #expect(ProcessTerminator.quit(app) == false)
            #expect(ProcessTerminator.forceQuit(app) == false)
        }
    }
}

@Suite struct TranslationTests {
    private var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent() }

    private func matches(_ pattern: String, in text: String) throws -> [String] {
        try NSRegularExpression(pattern: pattern).matches(in: text, range: NSRange(text.startIndex..., in: text))
            .map { String(text[Range($0.range(at: $0.numberOfRanges - 1), in: text)!]) }
    }

    @Test func russianCoversEveryStringWithTheSamePlaceholders() throws {
        let sources = root.appendingPathComponent("Sources")
        var keys = Set<String>()
        for case let file as URL in try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        where file.pathExtension == "swift" {
            keys.formUnion(try matches(#"tr\("([^"]+)""#, in: String(contentsOf: file, encoding: .utf8)))
        }
        let table = try #require(NSDictionary(contentsOf: root.appendingPathComponent("Resources/ru.lproj/Localizable.strings")) as? [String: String])
        #expect(keys == Set(table.keys))
        for (key, value) in table {
            let specifier = #"%(?:\.\d+)?[@dfs%]"#
            #expect(try matches(specifier, in: key) == matches(specifier, in: value), "\(key)")
        }
    }
}
