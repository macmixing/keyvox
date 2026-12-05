// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KeyVoxVoiceCreation",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(path: "../../Packages/KeyVoxTTS"),
    ],
    targets: [
        .executableTarget(
            name: "KeyVoxVoiceCreation",
            dependencies: [
                .product(name: "KeyVoxTTS", package: "KeyVoxTTS"),
            ]
        ),
    ]
)
