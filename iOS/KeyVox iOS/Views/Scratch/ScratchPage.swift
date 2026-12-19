import KeyVoxClips
import SwiftUI

struct ScratchPage: View {
    private static let savingLineTextSize: CGFloat = 15

    @Binding var text: String
    /// The clip Add is making from the text, whose shape and color pickers sit above the text, as
    /// in the clip editor; nil while Add is not open.
    @Binding var newClip: Clip?
    let look: PageTextEditor.Look
    let focusesOnOpen: Bool
    let saveFailed: Bool
    /// The line the empty page shows where writing begins; nil for none.
    let placeholder: PageTextEditor.Placeholder?
    /// Whether the line that says what saving does shows under the pickers.
    let showsSavingLine: Bool
    /// The Clip saved card, which takes the pickers' place above the text while they are closed;
    /// nil for none.
    let savedClipCard: ClipSavedCard.Model?
    let onAddToToolbar: () -> Void
    let onCloseSavedClipCard: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stripHeight = PageLayout.edgeFadeLength
    /// How tall the layer that holds the counts is. It reaches past the page to the bottom of the
    /// screen while the keyboard is up.
    @State private var bottomLayerHeight: CGFloat = 0

    var body: some View {
        GeometryReader { geometry in
            let margin = PageLayout.pageMargin(forPageWidth: geometry.size.width)
            let isKeyboardUp = bottomLayerHeight > geometry.size.height + 1
            VStack(spacing: 0) {
                // The pickers slide in from the top and push the text down.
                if let clip = newClip {
                    VStack(spacing: 0) {
                        // The pickers keep the last clip while they slide away after Add closes.
                        ClipLookPickers(clip: Binding(get: { newClip ?? clip }, set: { newClip = $0 }), theme: look.theme)

                        if showsSavingLine {
                            savingLine
                        }
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                } else if let savedClipCard {
                    ClipSavedCard(model: savedClipCard, onAddToToolbar: onAddToToolbar, onClose: onCloseSavedClipCard)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }

                editor(bottomInset: isKeyboardUp ? PageLayout.edgeFadeLength / 2 : stripHeight)
            }
                .frame(maxWidth: PageLayout.columnWidth(for: look.textSize))
                .padding(.horizontal, margin)
                .frame(maxWidth: .infinity)
                .overlay {
                    // The counts stay at the bottom of the screen, under the keyboard, and are
                    // hidden while it is up. The page ends above the room the system keeps clear
                    // along the bottom of the screen, so the counts move halfway down into it.
                    ScratchCountStrip(count: PageTextCount(text), theme: look.theme, saveFailed: saveFailed)
                        .frame(maxWidth: PageLayout.columnWidth(for: look.textSize))
                        .padding(.horizontal, margin)
                        .frame(maxWidth: .infinity)
                        .allowsHitTesting(false)
                        .background {
                            LinearGradient(
                                stops: [
                                    .init(color: look.theme.pageColor.opacity(0), location: 0),
                                    .init(color: look.theme.pageColor, location: 0.5)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .allowsHitTesting(false)
                        }
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { stripHeight = $0 }
                        .offset(y: isKeyboardUp ? 0 : geometry.safeAreaInsets.bottom / 2)
                        .opacity(isKeyboardUp ? 0 : 1)
                        .accessibilityHidden(isKeyboardUp)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bottomLayerHeight = $0 }
                        .ignoresSafeArea(.keyboard, edges: .bottom)
                }
        }
    }

    /// What saving the page as a clip does, in the page's own typeface and text color.
    private var savingLine: some View {
        Text(ScratchCopy.savingLine)
            .font(look.font.font(size: Self.savingLineTextSize))
            .foregroundStyle(look.theme.textColor.opacity(0.7))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 12)
    }

    @ViewBuilder
    private func editor(bottomInset: CGFloat) -> some View {
        let editor = PageTextEditor(
            text: $text,
            look: look,
            accessibilityLabel: ScratchCopy.pageName,
            bottomInset: bottomInset,
            focusesOnOpen: focusesOnOpen,
            placeholder: placeholder
        )
        if #available(iOS 27.0, *) {
            editor.toolbarMinimizationBehavior(.never, for: .navigationBar)
        } else {
            editor
        }
    }
}
