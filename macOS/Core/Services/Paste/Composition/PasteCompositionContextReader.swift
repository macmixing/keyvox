import Foundation

/// Lets the steps that run back to back before an insertion share one focused context,
/// because reading it again copies the target's full text again.
final class PasteCompositionContextReader: PasteFocusedContextReading {
    private let axInspector: PasteFocusedContextReading
    private var isComposing = false
    private var sharedContext: PasteInsertionContext?

    init(axInspector: PasteFocusedContextReading) {
        self.axInspector = axInspector
    }

    func beginComposition() {
        isComposing = true
        sharedContext = nil
    }

    func endComposition() {
        isComposing = false
        sharedContext = nil
    }

    func focusedInsertionContext() -> PasteInsertionContext? {
        if let sharedContext {
            return sharedContext
        }

        let context = axInspector.focusedInsertionContext()
        // An incomplete context is read again, since the target may answer the next request.
        if isComposing, let context, context.hasCompletePrecedingContext {
            sharedContext = context
        }
        return context
    }
}
