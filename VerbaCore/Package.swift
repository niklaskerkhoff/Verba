// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "VerbaCore",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "VerbaCore", targets: ["VerbaCore"]),
        .library(name: "VerbaEngines", targets: ["VerbaEngines"]),
    ],
    dependencies: [
        // WhisperKit, now distributed as "Argmax Open-Source SDK".
        .package(url: "https://github.com/argmaxinc/argmax-oss-swift.git", from: "1.1.1"),
        // llama.cpp (official XCFramework) for the local cleanup model.
        .package(url: "https://github.com/mattt/llama.swift.git", from: "3.1.1"),
    ],
    targets: [
        // Headless logic without third-party dependencies.
        .target(
            name: "VerbaCore",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        // Speech-to-text and cleanup engines (WhisperKit, Apple Speech,
        // FoundationModels, llama.cpp).
        .target(
            name: "VerbaEngines",
            dependencies: [
                "VerbaCore",
                .product(name: "WhisperKit", package: "argmax-oss-swift"),
                .product(name: "LlamaSwift", package: "llama.swift"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "VerbaCoreTests",
            dependencies: ["VerbaCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "VerbaEnginesTests",
            dependencies: ["VerbaEngines"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
