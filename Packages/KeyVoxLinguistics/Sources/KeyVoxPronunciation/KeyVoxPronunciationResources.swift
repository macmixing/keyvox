import Foundation
import KeyVoxLinguistics

public enum KeyVoxPronunciationResources {
    private static let storage = LinguisticsResourceBundleStorage()

    public static func configure(bundleURL: URL) throws {
        guard let bundle = Bundle(url: bundleURL) else {
            throw KeyVoxLinguisticsResources.ConfigurationError.invalidBundle
        }
        try storage.configure(bundle)
    }

    static func url(named name: String, extension ext: String) -> URL? {
        let bundle = storage.resolve { .module }
        return bundle.url(forResource: name, withExtension: ext, subdirectory: "Pronunciation")
            ?? bundle.url(forResource: name, withExtension: ext)
    }

    public static var licensesText: String? {
        text(named: "LICENSES", extension: "md")
    }

    public static var sourcesLockText: String? {
        text(named: "sources.lock", extension: "json")
    }

    private static func text(named name: String, extension ext: String) -> String? {
        guard let url = url(named: name, extension: ext) else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }
}
