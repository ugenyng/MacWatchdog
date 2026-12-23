import Cocoa

final class AppDelegate: NSObject, NSApplicationDelegate, MenuActions {
    private static let graphKey = "showGraph"

    private let demo: Bool
    private let cores: Int
    private let monitor = SystemMonitor()
    private lazy var menuBuilder = MenuBuilder(target: self)
    private var statusItem: NSStatusItem!
    private var timer: Timer?
    private var history = LoadHistory()
    private var alertPolicy = AlertPolicy()
    private var popover: NSPopover?
    private var isSampling = false

    private var showGraph: Bool {
        get { UserDefaults.standard.object(forKey: Self.graphKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.graphKey) }
    }

    /// Demo mode shows sample data, reads nothing from the Mac and never stops a process.
    init(demo: Bool) {
        self.demo = demo
        cores = demo ? DemoData.cores : ProcessInfo.processInfo.processorCount
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "…"

        if demo {
            DemoData.load.forEach { history.push($0) }
            // The menu bar needs a moment to place the icon before the alert can point at it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.show(DemoData.snapshot) }
            return
        }
        update()
        let timer = Timer(timeInterval: 10, repeats: true) { [weak self] _ in self?.update() }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Reads the system in the background, then updates the menu on the main thread.
    private func update() {
        guard !demo, !isSampling else { return }
        isSampling = true
        DispatchQueue.global(qos: .utility).async { [weak self, monitor] in
            let snap = monitor.snapshot()
            DispatchQueue.main.async {
                guard let self else { return }
                self.isSampling = false
                self.history.push(snap.load)
                self.show(snap)
            }
        }
    }

    private func show(_ snap: SystemSnapshot) {
        let status = WatchdogStatus.compute(load: snap.load, swapGB: snap.swapUsedGB, cores: cores)
        lastSnapshot = snap

        if let button = statusItem.button {
            if showGraph, let graph = Sparkline.image(samples: history.samples, cores: cores) {
                button.image = graph
                button.title = ""
            } else {
                button.image = nil
                button.title = "\(status.emoji) \(String(format: "%.2f", snap.load))"
            }
            button.setAccessibilityLabel(MenuBuilder.title(snap, cores: cores))
            button.toolTip = MenuBuilder.summary(snap)
        }
        statusItem.menu = menuBuilder.build(from: snap, history: history.samples, cores: cores, showGraph: showGraph)

        if alertPolicy.shouldAlert(status: status) { showAlert(snap) }
    }

    private var lastSnapshot: SystemSnapshot?

    // MARK: Overload alert

    static func alertMessage(_ snap: SystemSnapshot, suspect: AppUsage?) -> String {
        var text = tr("Load %.2f", snap.load) + ", " + tr("swap %.1f GB", snap.swapUsedGB) + "."
        if let suspect {
            text += " " + tr("Top app: %@ (%d%% CPU, %d MB).", suspect.name, Int(suspect.cpu.rounded()), suspect.memoryMB)
        }
        return text
    }

    private func showAlert(_ snap: SystemSnapshot) {
        let suspect = snap.mainSuspect(cores: cores)
        let message = Self.alertMessage(snap, suspect: suspect)
        if !demo {
            Notifier.send(title: tr("Your Mac is overloaded"), body: message)
            AlertSound.current.play()
        }

        guard let button = statusItem.button else { return }
        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentViewController = AlertViewController(
            message: message, suspect: suspect,
            onQuit: { [weak self, weak popover] app in
                popover?.performClose(nil)
                self?.quit(app)
            },
            onDismiss: { [weak popover] in popover?.performClose(nil) })
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        self.popover = popover
        if !demo {
            DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak popover] in popover?.performClose(nil) }
        }
    }

    // MARK: Menu actions

    func quitApp(_ sender: NSMenuItem) {
        guard let app = sender.representedObject as? AppUsage else { return }
        quit(app)
    }

    func forceQuitApp(_ sender: NSMenuItem) {
        guard let app = sender.representedObject as? AppUsage,
              confirm(tr("Force quit %@?", app.name), tr("Unsaved changes in this app will be lost."), button: tr("Force Quit")),
              !demo else { return }
        if !ProcessTerminator.forceQuit(app) { reportFailure(app.name) }
        update()
    }

    func stopProcess(_ sender: NSMenuItem) {
        guard let process = sender.representedObject as? ProcessUsage,
              confirm(tr("Stop %@?", process.name),
                      tr("%@ (PID %d) is not part of an app. Stop it only if you know what it does.", process.path, Int(process.pid)),
                      button: tr("Stop")),
              !demo else { return }
        if !ProcessTerminator.stop(process) { reportFailure(process.name) }
        update()
    }

    func restartMac(_ sender: NSMenuItem) {
        guard confirm(tr("Restart the Mac?"), tr("Apps will be asked to save unsaved work."), button: tr("Restart")), !demo else { return }
        var error: NSDictionary?
        NSAppleScript(source: "tell application \"System Events\" to restart")?.executeAndReturnError(&error)
        if error != nil {
            showMessage(tr("The Mac could not be restarted"), tr("Use Apple menu > Restart instead."))
        }
    }

    func setSound(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let sound = AlertSound(rawValue: raw) else { return }
        AlertSound.current = sound
        sound.play()
        redraw()
    }

    func toggleGraph(_ sender: NSMenuItem) {
        showGraph.toggle()
        redraw()
    }

    func refresh(_ sender: NSMenuItem) { update() }
    func quitWatchdog(_ sender: NSMenuItem) { NSApp.terminate(nil) }

    private func redraw() { if let lastSnapshot { show(lastSnapshot) } }

    private func quit(_ app: AppUsage) {
        guard !demo else { return }
        if !ProcessTerminator.quit(app) { reportFailure(app.name) }
        update()
    }

    private func reportFailure(_ name: String) {
        showMessage(tr("%@ could not be stopped", name), tr("It may have already quit, or it belongs to another user."))
    }

    private func showMessage(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    /// Cancel is the default button, so Return never confirms.
    private func confirm(_ title: String, _ text: String, button: String) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = text
        alert.addButton(withTitle: tr("Cancel"))
        alert.addButton(withTitle: button).hasDestructiveAction = true
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertSecondButtonReturn
    }
}
