import Foundation
#if canImport(NaturalLanguage)
import NaturalLanguage
#endif

/// The language a transcript is written in, for engines that report none.
enum DictationTextLanguage {
    /// The dominant language's code, or nil when it cannot be told or the platform cannot tell.
    static func identify(_ text: String) -> String? {
        #if canImport(NaturalLanguage)
        guard let language = NLLanguageRecognizer.dominantLanguage(for: text), language != .undetermined else {
            return nil
        }
        return language.rawValue
        #else
        return nil
        #endif
    }
}

extension DictationLocaleContext {
    /// When the recognizer reported no language and the configured language is automatic or unset,
    /// the language the text is written in. Otherwise unchanged.
    public func resolvingLanguage(of text: String) -> DictationLocaleContext {
        guard asrLanguageCode == nil,
              configuredLanguageCode.map({ $0 == DictationLanguage.automatic.rawValue }) ?? true
        else { return self }
        return withASRLanguageCode(DictationTextLanguage.identify(text))
    }
}
