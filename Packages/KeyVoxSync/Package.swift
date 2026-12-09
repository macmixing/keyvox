// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "KeyVoxSync",
    platforms: [
        .iOS(.v18),
        .macOS(.v13),
    ],
    products: [
        .library(
            name: "KeyVoxSync",
            targets: ["KeyVoxSync"]
        ),
    ],
    targets: [
        .target(
            name: "KeyVoxSync",
            resources: [
                .process("Layout/KeyVoxData.xcdatamodeld"),
            ]
        ),
        .testTarget(
            name: "KeyVoxSyncTests",
            dependencies: ["KeyVoxSync"]
        ),
    ]
)
