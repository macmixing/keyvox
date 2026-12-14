import Foundation
import KeyVoxLinguistics
import KeyVoxPronunciation

/// A joined sentence keeps its first word's capital only when the word is a name. For each break the
/// tagger replaces with a space, adds the lowercase edit for the next word when its capital only
/// marked the removed sentence start.
public struct DictationJoinedWordCasing {
    let continuationCapital: ContinuationCapital

    public init(linguisticAnalyzer: any LinguisticAnalyzing) {
        continuationCapital = ContinuationCapital(
            pronunciationLookup: PronunciationLexicon.shared.pronunciationLookup,
            linguisticAnalyzer: linguisticAnalyzer
        )
    }

    public func completing(
        _ edits: [DictationTextTagEdit],
        in input: DictationTextTaggerInput,
        includesApostrophe: (String) -> Bool
    ) -> [DictationTextTagEdit] {
        let words = DictationWordSpan.tokenize(input.text, includesApostrophe: includesApostrophe)
        let cased = Set(edits.compactMap { edit -> Int? in
            guard case .setCasing(let index, _) = edit else { return nil }
            return index
        })
        let text = input.text as NSString
        let lowercased = edits.compactMap { edit -> DictationTextTagEdit? in
            guard case .replaceBoundary(let index, .space) = edit, !cased.contains(index),
                  words.indices.contains(index), let gap = words[index].boundary else { return nil }
            // Judge the word as it reads once the sentences are joined.
            let joined = text.replacingCharacters(in: gap, with: " ")
            let word = NSRange(location: words[index].range.location + 1 - gap.length, length: words[index].range.length)
            let rest = NSRange(location: word.location, length: (joined as NSString).length - word.location)
            let language = input.localeContext.asrLanguageCode ?? input.localeContext.configuredLanguageCode
            guard continuationCapital.lowercasableWord(in: joined, startingAt: rest, languageCode: language) == word
            else { return nil }
            return .setCasing(wordIndex: index, casing: .lowercase)
        }
        return edits + lowercased
    }
}
