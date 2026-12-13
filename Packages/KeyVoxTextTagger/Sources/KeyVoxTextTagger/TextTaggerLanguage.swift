import KeyVoxCore

enum TextTaggerLanguage: String {
    case english = "en"

    init?(_ context: DictationLocaleContext) {
        guard let code = context.asrLanguageCode ?? context.configuredLanguageCode,
              let base = code.split(whereSeparator: { $0 == "-" || $0 == "_" }).first else { return nil }
        self.init(rawValue: base.lowercased())
    }
}
