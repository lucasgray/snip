// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Snip",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "SnipCore", swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(
            name: "Snip",
            dependencies: ["SnipCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "SnipCoreTests",
            dependencies: ["SnipCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "SnipTests",
            dependencies: ["Snip", "SnipCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
