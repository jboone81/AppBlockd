// swift-tools-version: 6.3
import PackageDescription

let package = Package(
    name: "AppBlock",
    platforms: [.macOS(.v13)],
    targets: [
        // Root daemon that enforces blocks
        .executableTarget(name: "appblockd", path: "Sources/appblockd"),
        // SwiftUI app (stop sign window)
        .executableTarget(name: "AppBlockApp", path: "Sources/AppBlockApp"),
        .testTarget(name: "appblockdTests", dependencies: ["appblockd"]),
    ],
    swiftLanguageModes: [.v5]
)
