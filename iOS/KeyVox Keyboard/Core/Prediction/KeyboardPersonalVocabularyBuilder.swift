import Foundation
import KeyVoxPredictiveKeyboard

/// Builds the user's personal vocabulary from their KeyVox Dictionary and the system
/// lexicon. The lexicon's names, such as contacts, are known names; its text replacements
/// expand.
enum KeyboardPersonalVocabularyBuilder {
    static func vocabulary(from sources: KeyboardVocabularySources) -> PersonalVocabulary {
        var knownNames: [String] = []
        var replacements: [PersonalVocabulary.TextReplacement] = []
        for entry in sources.lexiconEntries {
            if entry.userInput.caseInsensitiveCompare(entry.documentText) == .orderedSame {
                knownNames.append(entry.documentText)
            } else {
                replacements.append(PersonalVocabulary.TextReplacement(
                    shortcut: entry.userInput,
                    expansion: entry.documentText
                ))
            }
        }
        return PersonalVocabulary(
            words: sources.dictionaryPhrases,
            knownNames: knownNames,
            textReplacements: replacements
        )
    }
}
