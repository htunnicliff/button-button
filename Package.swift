// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "KeyTuner",
    platforms: [.macOS(.v13)],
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
