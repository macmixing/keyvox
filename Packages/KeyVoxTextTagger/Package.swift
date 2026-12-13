// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "KeyVoxTextTagger",
    platforms: [.macOS("13.3"), .iOS("18.0")],
    products: [.library(name: "KeyVoxTextTagger", targets: ["KeyVoxTextTagger"])],
    dependencies: [.package(path: "../KeyVoxCore")],
    targets: [
        .target(name: "CTextTaggerMath"),
        .target(name: "KeyVoxTextTagger", dependencies: ["KeyVoxCore", "CTextTaggerMath"]),
        .testTarget(name: "KeyVoxTextTaggerTests", dependencies: ["KeyVoxTextTagger"])
    ],
    cLanguageStandard: .c11
)
