public struct ParakeetParams: Sendable {
    public static var `default`: ParakeetParams {
        ParakeetParams()
    }

    public var languageCode: String?
    public var enableTimestamps: Bool
    public var maxAlternatives: Int
    /// Whether results come with their `recording`, which other wordings can be compared with.
    public var keepsRecording: Bool

    public init(
        languageCode: String? = nil,
        enableTimestamps: Bool = false,
        maxAlternatives: Int = 1,
        keepsRecording: Bool = false
    ) {
        self.languageCode = languageCode
        self.enableTimestamps = enableTimestamps
        self.maxAlternatives = max(1, maxAlternatives)
        self.keepsRecording = keepsRecording
    }
}
