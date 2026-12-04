/// Whether the Speak reader shows its dock of playback controls under the page.
enum SpeakReaderDockVisibility: String, CaseIterable {
    case shown
    case hidden

    static let `default`: SpeakReaderDockVisibility = .shown

    var isShown: Bool { self == .shown }

    init(isShown: Bool) {
        self = isShown ? .shown : .hidden
    }
}
