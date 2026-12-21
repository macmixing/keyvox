// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "KeyVoxCore",
    defaultLocalization: "en",
    platforms: [
        .macOS("13.3"),
        .iOS("18.0"),
    ],
    products: [
        .library(
            name: "KeyVoxCore",
            targets: ["KeyVoxCore"]
        ),
    ],
    dependencies: [
        .package(path: "../KeyVoxState"),
        .package(path: "../KeyVoxLinguistics"),
        .package(path: "../KeyVoxWhisper"),
        .package(path: "../KeyVoxParakeet"),
        .package(path: "../KeyVoxVoiceActivity"),
    ],
    targets: [
        .target(
            name: "KeyVoxCore",
            dependencies: [
                .product(name: "KeyVoxState", package: "KeyVoxState"),
                .product(name: "KeyVoxLinguistics", package: "KeyVoxLinguistics"),
                .product(name: "KeyVoxPronunciation", package: "KeyVoxLinguistics"),
                .product(name: "KeyVoxWhisper", package: "KeyVoxWhisper"),
                .product(name: "KeyVoxParakeet", package: "KeyVoxParakeet"),
                .product(name: "KeyVoxVoiceActivity", package: "KeyVoxVoiceActivity"),
            ],
            resources: [
                .process("Resources"),
            ]
        ),
        .testTarget(
            name: "KeyVoxCoreTests",
            dependencies: [
                "KeyVoxCore",
                .product(name: "KeyVoxLinguistics", package: "KeyVoxLinguistics"),
                .product(name: "KeyVoxPronunciation", package: "KeyVoxLinguistics"),
                .product(name: "KeyVoxVoiceActivity", package: "KeyVoxVoiceActivity"),
                .product(name: "KeyVoxWhisper", package: "KeyVoxWhisper"),
            ]
        ),
    ]
)
