// swift-tools-version: 5.9
import PackageDescription

// OfflineFlowCore is deliberately pure Foundation so the cleanup rules,
// shared-store and handoff logic can be unit-tested on macOS (`swift test`)
// without a simulator, a microphone, or any model weights.
// The iOS app + keyboard extension targets are created in Xcode (see
// docs/XCODE_SETUP.md) and link this package as a local dependency.
let package = Package(
    name: "OfflineFlow",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "OfflineFlowCore", targets: ["OfflineFlowCore"]),
    ],
    targets: [
        .target(name: "OfflineFlowCore"),
        .testTarget(name: "OfflineFlowCoreTests", dependencies: ["OfflineFlowCore"]),
    ]
)
