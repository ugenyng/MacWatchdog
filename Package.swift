// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacWatchdog",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "MacWatchdog"),
        .testTarget(name: "MacWatchdogTests", dependencies: ["MacWatchdog"]),
    ],
    swiftLanguageModes: [.v5]
)
