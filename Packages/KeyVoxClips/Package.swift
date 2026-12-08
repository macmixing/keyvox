// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "KeyVoxClips",
    platforms: [
        .iOS(.v18),
        .macOS(.v13),
    ],
    products: [
        .library(
            name: "KeyVoxClips",
            targets: ["KeyVoxClips"]
        ),
    ],
    targets: [
        .target(name: "KeyVoxClips"),
        .testTarget(
            name: "KeyVoxClipsTests",
            dependencies: ["KeyVoxClips"]
        ),
    ]
)
