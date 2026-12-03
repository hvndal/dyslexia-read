// swift-tools-version:5.9
import PackageDescription

// Foundation-only logic. Builds and tests on Linux and macOS so the research rules
// (contrast, spacing, ruler dimming, speech timing, calibration) are verified without Xcode.
let package = Package(
    name: "DRCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "DRCore", targets: ["DRCore"])],
    targets: [
        .target(name: "DRCore"),
        .testTarget(name: "DRCoreTests", dependencies: ["DRCore"]),
    ]
)
