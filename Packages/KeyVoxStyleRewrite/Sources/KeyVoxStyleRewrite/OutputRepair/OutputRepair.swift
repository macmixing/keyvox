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
        languageCode: String?
    ) -> String {
        TextLinguistics.$provider.withValue(linguisticAnalyzer) {
            TextLinguistics.$processingLanguageCode.withValue(languageCode) {
                OutputRepair.repairModelOutput(original: original, rewritten: rewritten)
            }
        }
    }
}

enum OutputRepair {
    static func repairModelOutput(original: String, rewritten: String) -> String {
        RepairAnalysisCache.$current.withValue(RepairAnalysisCache()) {
            repaired(original: original, rewritten: rewritten)
        }
    }

    private static func repaired(original: String, rewritten: String) -> String {
        let punctuationRepaired = PunctuationRepair().repair(original: original, rewritten: rewritten)
        let terminalPunctuationRepaired = TerminalPunctuationBoundaryRepair().repair(
            original: original,
            rewritten: punctuationRepaired
        )
        let heardOriginal = SoundalikeNumberAgreement().settled(original: original, rewritten: terminalPunctuationRepaired)
        let settledOriginal = DictatedNumberAgreement().settled(original: heardOriginal, rewritten: terminalPunctuationRepaired)
        let addressRepaired = AddressFactRepair().repair(original: settledOriginal, rewritten: terminalPunctuationRepaired)
        let moneyRepaired = MoneyFactRepair().repair(original: settledOriginal, rewritten: addressRepaired)
        let numberEvidenceRepaired = NumberEvidenceRepair().repair(original: settledOriginal, rewritten: moneyRepaired)
        let apStyleRepaired = APStyleNumberRepair().repair(original: settledOriginal, rewritten: numberEvidenceRepaired)
        return apStyleRepaired
    }
}
