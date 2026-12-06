import Foundation

/// One of Apple's letter layouts as its file in `PredictiveData/letter_layouts` holds it: its name,
/// its letter rows, and how its shift and delete keys are drawn. Reading it opens only that file,
/// so a host that does not type, such as the KeyVox app reading the keyboard extension's copy, can
/// draw a layout's rows without loading a language.
public struct LetterKeyLayoutFile: Decodable, Equatable, Sendable {
    /// Apple's name for the layout, such as `QWERTZ-German`.
    public let identifier: String
    /// Whether a keyboard draws shift and delete across the padding beside them.
    public let shiftAndDeleteFillPadding: Bool
    /// The letter rows, top to bottom.
    public let rows: [LetterKeyRow]

    /// Where the layout named `identifier` is kept in the `PredictiveData` folder at
    /// `predictiveDataURL`.
    public static func url(identifier: String, predictiveDataURL: URL) -> URL {
        predictiveDataURL
            .appendingPathComponent("letter_layouts", isDirectory: true)
            .appendingPathComponent("\(identifier).json", isDirectory: false)
    }

    /// The layout named `identifier` in the copy of the typing package's data inside the app or
    /// extension bundle at `bundleURL`, or nil when that copy lacks it or its file does not decode
    /// or names another layout.
    public init?(identifier: String, containingBundleURL bundleURL: URL) {
        let predictiveData = bundleURL
            .appendingPathComponent(TypingLanguageCatalog.resourceBundleName, isDirectory: true)
            .appendingPathComponent("PredictiveData", isDirectory: true)
        guard let data = try? Data(contentsOf: Self.url(identifier: identifier, predictiveDataURL: predictiveData)),
              let file = try? JSONDecoder().decode(LetterKeyLayoutFile.self, from: data),
              file.identifier == identifier else {
            return nil
        }
        self = file
    }
}
