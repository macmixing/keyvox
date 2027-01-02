/// A speech sound of the lexicon's pronunciations, in CMUdict's set without stress.
/// The vowels come first.
public enum Phoneme: UInt8, CaseIterable, Sendable {
    case aa, ae, ah, ao, aw, ay, eh, er, ey, ih, iy, ow, oy, uh, uw
    case b, ch, d, dh, f, g, hh, jh, k, l, m, n, ng, p, r, s, sh, t, th, v, w, y, z, zh

    /// As the lexicon writes them, in the order of the cases.
    private static let symbols = """
        AA AE AH AO AW AY EH ER EY IH IY OW OY UH UW \
        B CH D DH F G HH JH K L M N NG P R S SH T TH V W Y Z ZH
        """.split(separator: " ")

    private static let phonemesBySymbol = Dictionary(uniqueKeysWithValues: zip(symbols, allCases))

    public init?(symbol: Substring) {
        guard let phoneme = Self.phonemesBySymbol[symbol] else { return nil }
        self = phoneme
    }

    public var isVowel: Bool { rawValue <= Self.uw.rawValue }
}
