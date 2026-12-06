import UIKit

/// The parts of the clipboard Speak reads. Only `string` reads what was copied; the change
/// count and `hasStrings` never make iOS ask to paste.
@MainActor
protocol SpeakClipboardPasteboard: AnyObject {
    var changeCount: Int { get }
    var hasStrings: Bool { get }
    var string: String? { get }
}

extension UIPasteboard: SpeakClipboardPasteboard {}
