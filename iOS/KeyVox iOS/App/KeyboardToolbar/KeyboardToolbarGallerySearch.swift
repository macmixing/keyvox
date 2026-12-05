import Foundation

/// The button gallery's search: every offered button whose name, description, search words, or group name
/// contains the typed text, ignoring case. Buttons whose name starts with the text come first, then
/// those whose name contains it, then the rest, each in catalog order.
nonisolated enum KeyboardToolbarGallerySearch {
    /// What search reads of one button.
    struct Entry {
        let button: KeyboardToolbarButton
        let name: String
        /// The description, search words, and group name.
        let otherText: [String]
    }

    static func results(for text: String, in entries: [Entry]) -> [KeyboardToolbarButton] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query.isEmpty == false else { return entries.map(\.button) }
        let contains: (String) -> Bool = { $0.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        var startingWith: [KeyboardToolbarButton] = []
        var nameContaining: [KeyboardToolbarButton] = []
        var rest: [KeyboardToolbarButton] = []
        for entry in entries {
            if entry.name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive, .anchored]) != nil {
                startingWith.append(entry.button)
            } else if contains(entry.name) {
                nameContaining.append(entry.button)
            } else if entry.otherText.contains(where: contains) {
                rest.append(entry.button)
            }
        }
        return startingWith + nameContaining + rest
    }
}

extension KeyboardToolbarGallerySearch {
    /// The buttons the gallery offers that match `text`, read from the catalog.
    @MainActor
    static func results(for text: String) -> [KeyboardToolbarButton] {
        results(for: text, in: KeyboardToolbarButton.galleryButtons.map { button in
            Entry(
                button: button,
                name: button.name,
                otherText: [button.buttonDescription, button.searchWords, button.group.name]
            )
        })
    }
}
