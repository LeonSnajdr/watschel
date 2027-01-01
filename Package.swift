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
package.dependencies.append(.package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.2"))
package.targets.append(
    .executableTarget(
        name: "Watschel",
        dependencies: ["WatschelCore", .product(name: "Sparkle", package: "Sparkle")],
        linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]))
#endif
