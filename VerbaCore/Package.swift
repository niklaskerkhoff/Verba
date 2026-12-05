// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "VerbaCore",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "VerbaCore", targets: ["VerbaCore"]),
    ],
    targets: [
        .target(
            name: "VerbaCore",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "VerbaCoreTests",
            dependencies: ["VerbaCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
