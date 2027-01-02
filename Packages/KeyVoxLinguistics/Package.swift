// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KeyVoxLinguistics",
    platforms: [.macOS(.v13), .iOS(.v18)],
    products: [
        .library(name: "KeyVoxLinguistics", targets: ["KeyVoxLinguistics"]),
        .library(name: "KeyVoxPronunciation", targets: ["KeyVoxPronunciation"]),
    ],
    targets: [
        .target(
            name: "KeyVoxLinguistics",
            resources: [
                .copy("Resources/PERCEPTRON-LICENSE.txt"),
                .copy("Resources/aristocrat_titles.txt"),
                .copy("Resources/capitalized_spellings_de.txt"),
                .copy("Resources/capitalized_spellings_en.txt"),
                .copy("Resources/capitalized_spellings_fr.txt"),
                .copy("Resources/capitalized_spellings_es.txt"),
                .copy("Resources/example_phrases.txt"),
                .copy("Resources/first_names.txt"),
                .copy("Resources/greeting_phrases.txt"),
                .copy("Resources/name_titles.txt"),
                .copy("Resources/punctuation_name_phrases.txt"),
                .copy("Resources/quantity_nouns.txt"),
                .copy("Resources/region_names.txt"),
                .copy("Resources/setting_verbs.txt"),
                .copy("Resources/unit_names.txt"),
            ]
        ),
        .target(
            name: "KeyVoxPronunciation",
            dependencies: ["KeyVoxLinguistics"],
            resources: [.copy("Resources/Pronunciation")]
        ),
        .testTarget(name: "KeyVoxLinguisticsTests", dependencies: ["KeyVoxLinguistics"]),
        .testTarget(name: "KeyVoxPronunciationTests", dependencies: ["KeyVoxPronunciation"]),
    ]
)
