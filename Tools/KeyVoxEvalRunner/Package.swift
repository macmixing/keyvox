// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KeyVoxEvalRunner",
    platforms: [.macOS("13.3")],
    dependencies: [
        .package(path: "../../Packages/KeyVoxCore"),
        .package(path: "../../Packages/KeyVoxTextTagger"),
        .package(path: "../../Packages/KeyVoxLinguistics"),
    ],
    targets: [
        .executableTarget(
            name: "KeyVoxEvalRunner",
            dependencies: [
                .product(name: "KeyVoxCore", package: "KeyVoxCore"),
                .product(name: "KeyVoxLinguistics", package: "KeyVoxLinguistics"),
            ]
        ),
        .executableTarget(
            name: "TaggerReplay",
            dependencies: ["KeyVoxCore", "KeyVoxTextTagger", "KeyVoxLinguistics"]
        ),
        .executableTarget(
            name: "SeamReplay",
            dependencies: ["KeyVoxCore", "KeyVoxLinguistics"]
        ),
        .testTarget(name: "KeyVoxEvalRunnerTests", dependencies: ["KeyVoxEvalRunner"])
    ]
)
