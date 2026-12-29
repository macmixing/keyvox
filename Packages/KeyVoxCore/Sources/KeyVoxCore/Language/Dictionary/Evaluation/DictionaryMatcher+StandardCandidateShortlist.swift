extension DictionaryMatcher {
    /// The entries `selectBestStandardCandidate` can score for a window, in dictionary order.
    ///
    /// It scores an entry only when `ReplacementScorer.hasRequiredPhoneticSimilarity` holds for one of the observed
    /// forms, so an entry has to share a form's spelling, sound close enough to it, or, when stylized, have a
    /// fallback sound close enough to it. The extra form it derives per stylized entry needs no lookup of its own:
    /// that form requires the undropped spelling, which is always one of `observedForms`, to pass one of those same
    /// two sound comparisons at `minimumPhoneticSimilarity` or stricter.
    func standardCandidates(
        in entryIndex: DictionaryEntryIndex,
        observedForms: [ObservedForm]
    ) -> [CompiledEntry] {
        let observedPhonetics = Set(observedForms.map(\.phonetic))
        lazy var observedFallbacks = Set(observedForms.map { encoder.fallbackSignature(for: $0.normalized) })

        return entryIndex.entries(
            withAnyPhrase: observedForms.map(\.normalized),
            orPhonetic: { hasMinimumPhoneticSimilarity(observedPhonetics, $0) },
            orStylizedFallback: { hasMinimumPhoneticSimilarity(observedFallbacks, $0) }
        )
    }

    private func hasMinimumPhoneticSimilarity(_ observed: Set<String>, _ candidate: String) -> Bool {
        observed.contains { scorer.similarity(lhs: $0, rhs: candidate) >= scorer.minimumPhoneticSimilarity }
    }
}
