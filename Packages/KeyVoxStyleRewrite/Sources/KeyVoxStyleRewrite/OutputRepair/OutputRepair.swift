import Foundation
import KeyVoxLinguistics

actor OutputRepairExecutor {
    private let linguisticAnalyzer: any LinguisticAnalyzing

    init(linguisticAnalyzer: any LinguisticAnalyzing) {
        self.linguisticAnalyzer = linguisticAnalyzer
    }

    func repairModelOutput(
        original: String,
        rewritten: String,
        languageCode: String?,
        wording: RewriteWording? = nil
    ) -> String {
        TextLinguistics.$provider.withValue(linguisticAnalyzer) {
            TextLinguistics.$processingLanguageCode.withValue(languageCode) {
                OutputRepair.repairModelOutput(original: original, rewritten: rewritten, wording: wording)
            }
        }
    }
}

enum OutputRepair {
    static func repairModelOutput(original: String, rewritten: String, wording: RewriteWording? = nil) -> String {
        // Comes first so the other repairs also see the words that were put back.
        let rewritten = wording.map { SpokenWordsRepair(wording: $0).repair(original: original, rewritten: rewritten) } ?? rewritten
        let punctuationRepaired = PunctuationRepair().repair(original: original, rewritten: rewritten)
        let terminalPunctuationRepaired = TerminalPunctuationBoundaryRepair().repair(
            original: original,
            rewritten: punctuationRepaired
        )
        let addressRepaired = AddressFactRepair().repair(original: original, rewritten: terminalPunctuationRepaired)
        let moneyRepaired = MoneyFactRepair().repair(original: original, rewritten: addressRepaired)
        let numberEvidenceRepaired = NumberEvidenceRepair().repair(original: original, rewritten: moneyRepaired)
        let apStyleRepaired = APStyleNumberRepair().repair(original: original, rewritten: numberEvidenceRepaired)
        return apStyleRepaired
    }
}
