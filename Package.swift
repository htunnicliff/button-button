// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "KeyTuner",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(
            name: "KeyTuner",
            path: "Sources/KeyTuner",
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        .testTarget(
            name: "KeyTunerTests",
            dependencies: ["KeyTuner"],
            path: "Tests/KeyTunerTests"
        ),
    ]
)
