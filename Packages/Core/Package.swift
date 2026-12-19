// swift-tools-version: 6.0
import PackageDescription

// Pure Swift code shared by the iPhone and Watch apps.
// No Apple-only frameworks here, so it also builds and tests on Linux.
let package = Package(
    name: "Core",
    platforms: [.iOS("26.0"), .watchOS("26.0"), .macOS(.v15)],
    products: [
        .library(name: "Core", targets: ["Core"]),
    ],
    targets: [
        .target(name: "Core"),
        .testTarget(name: "CoreTests", dependencies: ["Core"]),
    ]
)
