// swift-tools-version: 5.9
// Core logic tests. Open LockMini.xcodeproj to build the apps.
import PackageDescription

let package = Package(
    name: "LockMiniCore",
    platforms: [.macOS(.v10_15)],
    products: [
        .library(name: "LockMiniCore", targets: ["LockMiniCore"])
    ],
    targets: [
        .target(name: "LockMiniCore"),
        .testTarget(name: "LockMiniCoreTests", dependencies: ["LockMiniCore"])
    ]
)
