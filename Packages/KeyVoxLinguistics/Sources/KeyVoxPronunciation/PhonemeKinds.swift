/// How many of each kind of sound something holds, which rules most pairs out without aligning them.
struct PhonemeKinds {
    private let counts: SIMD8<UInt8>

    init<Phonemes: Collection>(_ phonemes: Phonemes) where Phonemes.Element == Phoneme {
        counts = phonemes.reduce(into: SIMD8()) { counts, phoneme in counts[Self.kind(of: phoneme)] &+= 1 }
    }

    /// How many phonemes on both sides together have no counterpart of their kind.
    @inline(__always)
    func unmatched(in other: PhonemeKinds) -> Int {
        Int((pointwiseMax(counts, other.counts) &- pointwiseMin(counts, other.counts)).wrappedSum())
    }

    struct LeastCosts {
        let gap: Int32
        let changeOfKind: Int32

        /// How many phonemes may be unmatched before every alignment costs more than `limit`, or nil
        /// when the lengths alone do. What one side has too many of is either missed or heard as
        /// another kind, and a change of kind takes an unmatched phoneme of each side.
        func mostUnmatched(lengthDifference: Int, limit: Int32) -> Int? {
            let left = limit - gap * Int32(lengthDifference)
            guard left >= 0, changeOfKind > 0 else { return left >= 0 ? .max : nil }
            return lengthDifference + 2 * Int(left / changeOfKind)
        }
    }

    static let leastCosts = LeastCosts(
        gap: PhonemeCosts.gaps.min() ?? 0,
        changeOfKind: Phoneme.allCases.flatMap { first in
            Phoneme.allCases.filter { kind(of: $0) != kind(of: first) }.map { second in
                PhonemeCosts.substitutions[Int(first.rawValue) * PhonemeCosts.count + Int(second.rawValue)]
            }
        }.min() ?? 0
    )

    /// Groups of sounds that are rarely heard as one another.
    private static func kind(of phoneme: Phoneme) -> Int {
        switch phoneme {
        case .t, .d: 0
        case .k, .g: 1
        case .p, .b: 2
        case .ch, .jh: 3
        case .f, .v, .th, .dh, .s, .z, .sh, .zh: 4
        case .m, .n, .ng: 5
        default: 6
        }
    }
}
