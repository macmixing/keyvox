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
        analyzing(languageCode) { OutputRepair.repairModelOutput(original: original, rewritten: rewritten) }
    }

    func repairDictionaryWords(
        _ repair: DictionaryWordRepair,
        original: String,
        rewritten: String,
        languageCode: String?
    ) -> String {
        analyzing(languageCode) {
            RepairAnalysisCache.$current.withValue(RepairAnalysisCache()) {
                repair.repair(original: original, rewritten: rewritten)
            }
        }
    }

    private func analyzing(_ languageCode: String?, _ repair: () -> String) -> String {
        TextLinguistics.$provider.withValue(linguisticAnalyzer) {
            TextLinguistics.$processingLanguageCode.withValue(languageCode, operation: repair)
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
        let settledOriginal = SpokenCentsAgreement().settled(
            original: DictatedNumberAgreement().settled(original: original, rewritten: terminalPunctuationRepaired),
            rewritten: terminalPunctuationRepaired
        )
        let addressRepaired = AddressFactRepair().repair(original: settledOriginal, rewritten: terminalPunctuationRepaired)
        let currencyRepaired = DictatedCurrencyRepair().repair(original: settledOriginal, rewritten: addressRepaired)
        let moneyRepaired = MoneyFactRepair().repair(original: settledOriginal, rewritten: currencyRepaired)
        let numberEvidenceRepaired = NumberEvidenceRepair().repair(original: settledOriginal, rewritten: moneyRepaired)
        let apStyleRepaired = APStyleNumberRepair().repair(original: settledOriginal, rewritten: numberEvidenceRepaired)
        return apStyleRepaired
    }
}
