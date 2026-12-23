import Cocoa

let app = NSApplication.shared
let delegate = AppDelegate(demo: CommandLine.arguments.contains("--demo"))
app.delegate = delegate
app.run()
