import Cocoa

/// Tells a field that shows its own text from the hidden one an editor uses only to collect keyboard input.
enum PasteFieldVisibility {
    /// Hidden input fields are a few points wide or lie outside the window.
    private static let minimumTextSide: CGFloat = 10

    static func canShowText(fieldFrame: CGRect, windowFrame: CGRect?) -> Bool {
        guard fieldFrame.width >= minimumTextSide, fieldFrame.height >= minimumTextSide else { return false }
        return windowFrame?.intersects(fieldFrame) ?? true
    }
}
