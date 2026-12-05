import SwiftUI

/// One button in the gallery, drawn as its real key on a plate in the keyboard's backdrop, with its
/// name under it. A button already on the toolbar is dimmed and checked; a new one carries a New
/// badge sitting on the plate's top edge, clear of the key. Tapping a tile opens its details and
/// never adds the button.
struct KeyboardToolbarGalleryTile: View {
    /// The space between the plate's edge and the key.
    private static let platePadding: CGFloat = 5
    /// How far the New badge reaches down into the plate's padding, short of the key.
    private static let newBadgeDepth: CGFloat = 3

    let button: KeyboardToolbarButton
    let look: KeyboardToolbarLook
    let vibe: KeyboardToolbarVibeTitle
    let isOnToolbar: Bool
    let isNew: Bool
    let showsDetails: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                KeyboardToolbarKeyFace(button: button, look: look, vibe: vibe)
                    .frame(height: 44)
                    .opacity(isOnToolbar ? 0.4 : 1)
                    .padding(Self.platePadding)
                    .background {
                        RoundedRectangle(cornerRadius: 11)
                            .fill(look.backdrop)
                            .overlay {
                                RoundedRectangle(cornerRadius: 11)
                                    .strokeBorder(AppTheme.cardStroke, lineWidth: 1)
                            }
                    }
                    .overlay {
                        if showsDetails {
                            RoundedRectangle(cornerRadius: 11)
                                .stroke(.yellow, lineWidth: 1.5)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if isOnToolbar {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(.yellow)
                                .background(Circle().fill(AppTheme.screenBackground).padding(1))
                                .offset(x: 5, y: -5)
                                .accessibilityHidden(true)
                        }
                    }
                    .overlay(alignment: .top) {
                        if isNew {
                            KeyboardToolbarNewBadge(size: .small)
                                .visualEffect { content, proxy in
                                    content.offset(y: Self.newBadgeDepth - proxy.size.height)
                                }
                                .accessibilityHidden(true)
                        }
                    }

                Text(button.name)
                    .font(.appFont(12, variant: .light))
                    .foregroundStyle(.white.opacity(isOnToolbar ? 0.5 : 0.88))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PlatePressStyle())
        .accessibilityLabel(isOnToolbar ? KeyboardToolbarCopy.onToolbarLabel(button.name) : button.name)
        .accessibilityValue(isNew ? KeyboardToolbarCopy.newTitle : "")
        .accessibilityAddTraits(showsDetails ? .isSelected : [])
    }

    private struct PlatePressStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .scaleEffect(configuration.isPressed ? 0.95 : 1)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
        }
    }
}
