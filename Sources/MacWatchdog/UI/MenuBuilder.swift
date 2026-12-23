import Cocoa

/// Everything the menu can ask the app to do.
@objc protocol MenuActions {
    func quitApp(_ sender: NSMenuItem)
    func forceQuitApp(_ sender: NSMenuItem)
    func stopProcess(_ sender: NSMenuItem)
    func restartMac(_ sender: NSMenuItem)
    func setSound(_ sender: NSMenuItem)
    func toggleGraph(_ sender: NSMenuItem)
    func refresh(_ sender: NSMenuItem)
    func quitWatchdog(_ sender: NSMenuItem)
}

final class MenuBuilder {
    private weak var target: MenuActions?

    init(target: MenuActions) { self.target = target }

    func build(from snap: SystemSnapshot, history: [Double], cores: Int, showGraph: Bool) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        menu.addItem(headerItem(snap, history: history, cores: cores))
        menu.addItem(.separator())

        let heavy = snap.highUsage
        let others = snap.otherApps
        if !heavy.isEmpty {
            menu.addItem(textItem(tr("High usage"), size: 11, weight: .semibold))
            heavy.forEach { menu.addItem(appItem($0)) }
        }
        if !others.isEmpty {
            if !heavy.isEmpty { menu.addItem(.separator()) }
            menu.addItem(textItem(tr("Applications"), size: 11, weight: .semibold))
            others.prefix(8).forEach { menu.addItem(appItem($0)) }
        }
        if heavy.isEmpty && others.isEmpty {
            menu.addItem(textItem(tr("No active apps")))
        }

        if !snap.background.isEmpty {
            menu.addItem(.separator())
            menu.addItem(textItem(tr("Background processes"), size: 11, weight: .semibold))
            snap.background.prefix(3).forEach { menu.addItem(backgroundItem($0)) }
        }

        let warnings = warningItems(snap)
        if !warnings.isEmpty {
            menu.addItem(.separator())
            warnings.forEach(menu.addItem)
        }

        menu.addItem(.separator())
        menu.addItem(settingsItem(showGraph: showGraph))
        menu.addItem(actionItem(tr("Refresh"), #selector(MenuActions.refresh(_:)), key: "r"))
        menu.addItem(actionItem(tr("Quit MacWatchdog"), #selector(MenuActions.quitWatchdog(_:)), key: "q"))
        return menu
    }

    // MARK: Text

    static func title(_ snap: SystemSnapshot, cores: Int) -> String {
        let status = WatchdogStatus.compute(load: snap.load, swapGB: snap.swapUsedGB, cores: cores)
        return "MacWatchdog · " + (snap.uptimeMinutes < 3 ? tr("just started") : status.label)
    }

    static func summary(_ snap: SystemSnapshot) -> String {
        let uptime: String
        if snap.uptimeDays > 0 { uptime = tr("%dd", snap.uptimeDays) }
        else if snap.uptimeMinutes >= 60 { uptime = tr("%dh", snap.uptimeMinutes / 60) }
        else { uptime = tr("%dm", snap.uptimeMinutes) }
        var parts = [
            tr("Load %.2f", snap.load),
            tr("Swap %.1f / %.0f GB", snap.swapUsedGB, snap.swapTotalGB),
            tr("Uptime %@", uptime),
        ]
        if let battery = snap.batteryPercent { parts.append(tr("Battery %d%%", battery)) }
        return parts.joined(separator: " · ")
    }

    // MARK: Items

    private func headerItem(_ snap: SystemSnapshot, history: [Double], cores: Int) -> NSMenuItem {
        let title = NSTextField(labelWithString: Self.title(snap, cores: cores))
        title.font = .boldSystemFont(ofSize: 13)
        let summary = NSTextField(labelWithString: Self.summary(snap))
        summary.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        summary.textColor = .secondaryLabelColor

        let topRow = NSStackView(views: [title])
        topRow.distribution = .equalSpacing
        if let graph = Sparkline.image(samples: history, cores: cores, size: NSSize(width: 72, height: 18)) {
            topRow.addArrangedSubview(NSImageView(image: graph))
        }
        let stack = NSStackView(views: [topRow, summary])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        stack.edgeInsets = NSEdgeInsets(top: 4, left: 16, bottom: 4, right: 16)
        topRow.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32).isActive = true
        let width = max(title.intrinsicContentSize.width + 100, summary.intrinsicContentSize.width, 298) + 32
        stack.frame.size = NSSize(width: width.rounded(.up), height: stack.fittingSize.height)
        stack.autoresizingMask = .width

        let item = NSMenuItem()
        item.view = stack
        return item
    }

    private func appItem(_ app: AppUsage) -> NSMenuItem {
        let item = NSMenuItem(title: app.name, action: nil, keyEquivalent: "")
        item.image = UsageBar.image(cpu: app.cpu)
        item.attributedTitle = rowTitle(cpu: app.cpu, memoryMB: app.memoryMB, name: app.name)

        let submenu = NSMenu()
        submenu.autoenablesItems = false
        let processes = app.processes.count == 1 ? tr("1 process") : tr("%d processes", app.processes.count)
        submenu.addItem(textItem(processes + ", " + tr("%d MB", app.memoryMB)))
        submenu.addItem(.separator())
        let quit = actionItem(tr("Quit"), #selector(MenuActions.quitApp(_:)))
        quit.representedObject = app
        submenu.addItem(quit)
        let force = actionItem(tr("Force Quit…"), #selector(MenuActions.forceQuitApp(_:)))
        force.representedObject = app
        force.attributedTitle = NSAttributedString(string: force.title, attributes: [.foregroundColor: NSColor.systemRed])
        submenu.addItem(force)
        item.submenu = submenu
        return item
    }

    private func backgroundItem(_ process: ProcessUsage) -> NSMenuItem {
        // Another user's process (usually root) cannot be stopped from here, so the row only informs.
        let canStop = process.startToken != nil
        let item = NSMenuItem(title: process.name, action: nil, keyEquivalent: "")
        if canStop {
            item.title += "…"
            item.target = target
            item.action = #selector(MenuActions.stopProcess(_:))
            item.representedObject = process
        }
        item.isEnabled = canStop
        item.image = UsageBar.image(cpu: process.cpu)
        item.attributedTitle = rowTitle(cpu: process.cpu, memoryMB: process.memoryMB, name: item.title)
        item.toolTip = "\(process.path) (PID \(process.pid))"
        return item
    }

    private func rowTitle(cpu: Double, memoryMB: Int, name: String) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.tabStops = [
            NSTextTab(textAlignment: .right, location: 38),
            NSTextTab(textAlignment: .right, location: 108),
            NSTextTab(textAlignment: .left, location: 120),
        ]
        let shortName = name.count > 32 ? name.prefix(31) + "…" : name
        return NSAttributedString(
            string: "\t\(Int(cpu.rounded()))%\t\(tr("%d MB", memoryMB))\t\(shortName)",
            attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular), .paragraphStyle: style])
    }

    private func warningItems(_ snap: SystemSnapshot) -> [NSMenuItem] {
        var items: [NSMenuItem] = []
        if snap.thermalState == .serious || snap.thermalState == .critical {
            items.append(textItem(tr("The Mac is hot and may slow itself down"), color: .systemRed))
        }
        if snap.swapUsedGB > 10 {
            let item = actionItem(tr("Swap %.0f GB: restart the Mac…", snap.swapUsedGB), #selector(MenuActions.restartMac(_:)))
            item.attributedTitle = NSAttributedString(string: item.title, attributes: [.foregroundColor: NSColor.systemRed])
            items.append(item)
        }
        if snap.uptimeDays >= 5 {
            items.append(textItem(tr("%d days without a restart", snap.uptimeDays), color: .systemOrange))
        }
        return items
    }

    private func settingsItem(showGraph: Bool) -> NSMenuItem {
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        for sound in AlertSound.allCases {
            let item = actionItem(sound.label, #selector(MenuActions.setSound(_:)))
            item.representedObject = sound.rawValue
            item.state = AlertSound.current == sound ? .on : .off
            submenu.addItem(item)
        }
        submenu.addItem(.separator())
        let graph = actionItem(tr("Graph in the menu bar"), #selector(MenuActions.toggleGraph(_:)))
        graph.state = showGraph ? .on : .off
        submenu.addItem(graph)
        let item = NSMenuItem(title: tr("Settings"), action: nil, keyEquivalent: "")
        item.submenu = submenu
        return item
    }

    private func actionItem(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = target
        return item
    }

    /// A row that only informs. It uses a view, because the menu dims disabled text until it is hard to read.
    private func textItem(_ title: String, size: CGFloat = 12, weight: NSFont.Weight = .regular,
                          color: NSColor = .secondaryLabelColor) -> NSMenuItem {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color
        let text = label.intrinsicContentSize
        let row = NSView(frame: NSRect(x: 0, y: 0, width: text.width.rounded(.up) + 32, height: 24))
        row.autoresizingMask = .width
        label.frame = NSRect(x: 16 - 2, y: ((24 - text.height) / 2).rounded(), width: text.width.rounded(.up) + 4, height: text.height)
        row.addSubview(label)

        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        item.view = row
        return item
    }
}
