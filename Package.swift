// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Capsule",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Capsule",
            path: "Sources/Capsule",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
