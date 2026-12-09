import SwiftUI
import UIKit

/// A plain-text editor that sets every character in the shared page look.
struct PageTextEditor: UIViewRepresentable {
    struct Look: Equatable {
        let textSize: PageTextSize
        let theme: PageTheme
        let font: PageFont
        let lineSpacing: PageLineSpacing

        var attributes: [NSAttributedString.Key: Any] {
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = lineSpacing.addedSpacing(for: font, textSize: textSize)
            return [
                .font: font.uiFont(size: textSize.pointSize),
                .foregroundColor: UIColor(theme.textColor),
                .paragraphStyle: paragraph
            ]
        }
    }

    @Binding var text: String
    let look: Look
    let accessibilityLabel: String
    let bottomInset: CGFloat
    let focusesOnOpen: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeUIView(context: Context) -> TextView {
        let editor = TextView()
        editor.delegate = context.coordinator
        editor.pasteDelegate = context.coordinator
        editor.allowsEditingTextAttributes = false
        editor.backgroundColor = .clear
        // The cursor and selection are yellow, like a selection in the Speak reader.
        editor.tintColor = .systemYellow
        editor.accessibilityLabel = accessibilityLabel
        editor.keyboardDismissMode = .interactive
        // A swipe down puts the keyboard away even while the text is too short to scroll.
        editor.alwaysBounceVertical = true
        editor.textContainer.lineFragmentPadding = 0
        editor.focusesOnOpen = focusesOnOpen
        return editor
    }

    func updateUIView(_ editor: TextView, context: Context) {
        context.coordinator.text = $text
        // The keyboard matches the editor's own color scheme. Left to the system, it takes the
        // light or dark override of the page that presents the editor each time it comes back
        // after a panel, drawer, or sheet closes, which differs from the editor's own.
        editor.keyboardAppearance = context.environment.colorScheme == .dark ? .dark : .light
        editor.textContainerInset = UIEdgeInsets(
            top: PageLayout.edgeFadeLength / 2,
            left: 0,
            bottom: bottomInset,
            right: 0
        )
        guard editor.markedTextRange == nil else { return }
        if context.coordinator.look != look || editor.text != text {
            let selection = editor.selectedRange
            let attributes = look.attributes
            editor.attributedText = NSAttributedString(string: text, attributes: attributes)
            let length = text.utf16.count
            let location = min(selection.location, length)
            editor.selectedRange = NSRange(location: location, length: min(selection.length, length - location))
            editor.typingAttributes = attributes
            context.coordinator.look = look
        }
    }

    final class TextView: UITextView {
        var focusesOnOpen = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, focusesOnOpen else { return }
            focusesOnOpen = false
            becomeFirstResponder()
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate, UITextPasteDelegate {
        var text: Binding<String>
        var look: Look?

        init(text: Binding<String>) {
            self.text = text
        }

        func textViewDidChange(_ textView: UITextView) {
            text.wrappedValue = textView.text
        }

        func textPasteConfigurationSupporting(
            _ textPasteConfigurationSupporting: any UITextPasteConfigurationSupporting,
            combineItemAttributedStrings itemStrings: [NSAttributedString],
            for textRange: UITextRange
        ) -> NSAttributedString {
            let plainText = itemStrings.map { item in
                let string = NSMutableAttributedString(attributedString: item)
                let range = NSRange(location: 0, length: item.length)
                item.enumerateAttribute(.attachment, in: range, options: .reverse) { attachment, range, _ in
                    if attachment != nil {
                        string.deleteCharacters(in: range)
                    }
                }
                return string.string
            }.joined()
            return NSAttributedString(string: plainText, attributes: look?.attributes)
        }
    }
}
