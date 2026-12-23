import Cocoa

/// Stops apps and processes by PID. Nothing here goes through a shell, so an
/// unusual app name can never turn into a command.
enum ProcessTerminator {
    /// Asks the app to quit, like Cmd+Q. The app can still ask to save work.
    @discardableResult
    static func quit(_ app: AppUsage) -> Bool {
        let running = mainApplications(of: app)
        if !running.isEmpty { return running.map { $0.terminate() }.contains(true) }
        return signalAll(app.processes, SIGTERM)
    }

    /// Ends the app at once. Unsaved work is lost.
    @discardableResult
    static func forceQuit(_ app: AppUsage) -> Bool {
        let running = mainApplications(of: app)
        if !running.isEmpty { return running.map { $0.forceTerminate() }.contains(true) }
        return signalAll(app.processes, SIGKILL)
    }

    @discardableResult
    static func stop(_ process: ProcessUsage) -> Bool {
        isSameProcess(process) && kill(process.pid, SIGTERM) == 0
    }

    /// False when the process has ended, its PID was reused, or it belongs to another user.
    static func isSameProcess(_ process: ProcessUsage) -> Bool {
        guard process.pid > 1, let recorded = process.startToken,
              let current = ProcessSampler.resourceInfo(process.pid)?.startToken else { return false }
        return recorded == current
    }

    private static func mainApplications(of app: AppUsage) -> [NSRunningApplication] {
        let bundleName = (app.bundlePath as NSString).lastPathComponent
        return app.processes.filter(isSameProcess)
            .compactMap { NSRunningApplication(processIdentifier: $0.pid) }
            .filter { $0.bundleURL?.lastPathComponent == bundleName }
    }

    private static func signalAll(_ processes: [ProcessUsage], _ signal: Int32) -> Bool {
        processes.filter(isSameProcess).map { kill($0.pid, signal) == 0 }.contains(true)
    }
}
