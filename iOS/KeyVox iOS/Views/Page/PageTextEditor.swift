import SwiftUI
import UIKit

/// A plain-text editor that sets every character in the shared page look. While it is empty it can
/// show a placeholder where writing begins, a faint line in the page look that is never part of
/// the text.
struct PageTextEditor: UIViewRepresentable {
    /// How much of the text color an empty editor's placeholder keeps.
    private static let placeholderOpacity: Double = 0.45

    struct Placeholder: Equatable {
        let text: String
        /// What VoiceOver reads for the empty editor.
        let spokenText: String
    }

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
    /// The line an empty editor shows; nil for none.
    var placeholder: Placeholder? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeUIView(context: Context) -> TextView {
        let editor = TextView()
        editor.delegate = context.coordinator
        editor.pasteDelegate = context.coordinator
        editor.allowsEditingTextAttributes = false
        editor.backgroundColor = .clear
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
        // The cursor and selection take the page theme's text color.
        editor.tintColor = UIColor(look.theme.textColor)
        editor.textContainerInset = UIEdgeInsets(
            top: PageLayout.edgeFadeLength / 2,
            left: 0,
            bottom: bottomInset,
            right: 0
        )
        var placeholderAttributes = look.attributes
        placeholderAttributes[.foregroundColor] = UIColor(look.theme.textColor.opacity(Self.placeholderOpacity))
        editor.setPlaceholder(placeholder, attributes: placeholderAttributes)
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
            editor.updatePlaceholderVisibility(animated: false)
        }
    }

    final class TextView: UITextView {
        private static let placeholderFadeDuration: TimeInterval = 0.2

        var focusesOnOpen = false
        private let placeholderLabel = UILabel()
        private var placeholder: Placeholder?

        override init(frame: CGRect, textContainer: NSTextContainer?) {
            super.init(frame: frame, textContainer: textContainer)
            placeholderLabel.numberOfLines = 0
            placeholderLabel.isAccessibilityElement = false
            placeholderLabel.alpha = 0
            addSubview(placeholderLabel)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        /// An empty editor reads its placeholder to VoiceOver as its value.
        override var accessibilityValue: String? {
            get {
                guard text.isEmpty, let placeholder else { return super.accessibilityValue }
                return placeholder.spokenText
            }
            set { super.accessibilityValue = newValue }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, focusesOnOpen else { return }
            focusesOnOpen = false
            becomeFirstResponder()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            let width = max(bounds.width - textContainerInset.left - textContainerInset.right, 0)
            let height = placeholderLabel.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
            placeholderLabel.frame = CGRect(x: textContainerInset.left, y: textContainerInset.top, width: width, height: height)
        }

        func setPlaceholder(_ placeholder: Placeholder?, attributes: [NSAttributedString.Key: Any]) {
            let line = placeholder.map { NSAttributedString(string: $0.text, attributes: attributes) }
            let changed = self.placeholder != placeholder || placeholderLabel.attributedText != line
            self.placeholder = placeholder
            guard changed else { return }
            if let line {
                placeholderLabel.attributedText = line
            }
            setNeedsLayout()
            updatePlaceholderVisibility(animated: true)
        }

        /// The placeholder shows while the editor has one and no text, and fades as that changes.
        func updatePlaceholderVisibility(animated: Bool) {
            let alpha: CGFloat = placeholder != nil && text.isEmpty ? 1 : 0
            guard placeholderLabel.alpha != alpha else { return }
            guard animated, window != nil else {
                placeholderLabel.alpha = alpha
                return
            }
            UIView.animate(withDuration: Self.placeholderFadeDuration, delay: 0, options: .beginFromCurrentState) {
                self.placeholderLabel.alpha = alpha
            }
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
            (textView as? TextView)?.updatePlaceholderVisibility(animated: true)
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
