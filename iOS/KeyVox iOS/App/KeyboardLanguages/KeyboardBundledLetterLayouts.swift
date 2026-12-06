import Foundation
import KeyVoxTypingLanguageCatalog

/// The letter layouts the KeyVox keyboard bundles, read from the keyboard extension's copy of the
/// typing data, as `KeyboardBundledTypingLanguages` reads its languages.
enum KeyboardBundledLetterLayouts {
    /// The top letter row of the layout named `identifier`, or nil when the keyboard's data lacks it.
    static func topRow(ofLayout identifier: String) -> LetterKeyRow? {
        if let cached = topRows[identifier] {
            return cached
        }
        guard let plugIns = Bundle.main.builtInPlugInsURL,
              let extensions = try? FileManager.default.contentsOfDirectory(
                  at: plugIns,
                  includingPropertiesForKeys: nil,
                  options: [.skipsHiddenFiles]
              ) else {
            return nil
        }
        let row = extensions.lazy
            .compactMap { LetterKeyLayoutFile(identifier: identifier, containingBundleURL: $0) }
            .first?.rows.first
        topRows[identifier] = row
        return row
    }

    private static var topRows: [String: LetterKeyRow] = [:]
}
