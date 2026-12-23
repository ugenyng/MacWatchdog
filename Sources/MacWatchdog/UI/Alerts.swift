import Cocoa

enum AlertSound: String, CaseIterable {
    case pop = "Pop"
    case tink = "Tink"
    case off = "off"

    private static let key = "notifySound"

    static var current: AlertSound {
        get { UserDefaults.standard.string(forKey: key).flatMap(AlertSound.init) ?? .pop }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }

    var label: String { self == .off ? tr("No sound") : tr("Sound: %@", rawValue) }

    func play() {
        guard self != .off, let sound = NSSound(named: rawValue) else { return }
        sound.volume = 0.35
        sound.play()
    }
}

enum Notifier {
    /// macOS refuses its own notification API to apps without an Apple developer signature,
    /// so the banner goes through `osascript`. The text is passed as arguments, never as code.
    static func arguments(title: String, body: String) -> [String] {
        ["-e", "on run argv",
         "-e", "display notification (item 1 of argv) with title (item 2 of argv)",
         "-e", "end run", body, title]
    }

    static func send(title: String, body: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = arguments(title: title, body: body)
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch {
            log.error("notification failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}

/// The bubble under the menu bar icon that appears when the Mac is overloaded.
final class AlertViewController: NSViewController {
    private let message: String
    private let suspect: AppUsage?
    private let onQuit: (AppUsage) -> Void
    private let onDismiss: () -> Void

    init(message: String, suspect: AppUsage?, onQuit: @escaping (AppUsage) -> Void, onDismiss: @escaping () -> Void) {
        self.message = message
        self.suspect = suspect
        self.onQuit = onQuit
        self.onDismiss = onDismiss
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func loadView() {
        let title = NSTextField(labelWithString: tr("Your Mac is overloaded"))
        title.font = .boldSystemFont(ofSize: 14)
        let body = NSTextField(wrappingLabelWithString: message)
        body.font = .systemFont(ofSize: 12)
        body.textColor = .secondaryLabelColor
        body.preferredMaxLayoutWidth = 280
        body.widthAnchor.constraint(equalToConstant: 280).isActive = true

        // No default key on purpose: Return must never quit an app by accident.
        var buttons = [NSButton(title: tr("Dismiss"), target: self, action: #selector(dismissAlert))]
        if let suspect {
            buttons.append(NSButton(title: tr("Quit %@", suspect.name), target: self, action: #selector(quitSuspect)))
        }
        let buttonRow = NSStackView(views: buttons)
        let stack = NSStackView(views: [title, body, buttonRow])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)
        stack.setCustomSpacing(12, after: body)
        view = stack
        preferredContentSize = stack.fittingSize
    }

    @objc private func dismissAlert() { onDismiss() }
    @objc private func quitSuspect() { if let suspect { onQuit(suspect) } }
}
