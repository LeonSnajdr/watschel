// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Watschel",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "WatschelCore"),
        .testTarget(name: "WatschelCoreTests", dependencies: ["WatschelCore"]),
    ]
)

// The app needs AppKit. Everything above also builds on Linux, so the logic can be tested in Docker.
#if os(macOS)
package.targets.append(.executableTarget(name: "Watschel", dependencies: ["WatschelCore"]))
#endif
