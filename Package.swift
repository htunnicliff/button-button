// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "ButtonButton",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(
            name: "ButtonButton",
            path: "Sources/ButtonButton",
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        .testTarget(
            name: "ButtonButtonTests",
            dependencies: ["ButtonButton"],
            path: "Tests/ButtonButtonTests"
        ),
    ]
)
