public struct NoOpDictationTextTagger: DictationTextTagging {
    public init() {}

    public func tag(_ input: DictationTextTaggerInput) -> [DictationTextTagEdit] {
        []
    }
}
