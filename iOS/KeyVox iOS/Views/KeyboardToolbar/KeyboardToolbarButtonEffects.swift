import SwiftUI

extension View {
    /// One small sideways shake each time `count` rises, after a refused drop.
    func keyboardToolbarShake(count: Int, motion: KeyboardToolbarMotion) -> some View {
        keyframeAnimator(initialValue: CGFloat(0), trigger: motion.reduceMotion ? 0 : count) { view, offset in
            view.offset(x: offset)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(-4, duration: 0.09)
                CubicKeyframe(3, duration: 0.105)
                CubicKeyframe(0, duration: 0.105)
            }
        }
    }

    /// An empty space's outline, shown at its full width or squeezed to nothing toward its middle,
    /// fading with it, so that it grows out and shrinks in as its space opens and closes. Its
    /// height never changes; with Reduce Motion it only fades.
    func keyboardToolbarOutlineReveal(isShown: Bool, motion: KeyboardToolbarMotion) -> some View {
        scaleEffect(x: isShown || motion.reduceMotion ? 1 : 0, y: 1, anchor: .center)
            .opacity(isShown ? 1 : 0)
    }

    /// A slide a little to the side and back each time `count` rises, showing that a button moves.
    func keyboardToolbarNudge(count: Int) -> some View {
        keyframeAnimator(initialValue: CGFloat(0), trigger: count) { view, offset in
            view.offset(x: offset)
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(7, duration: 0.3)
                CubicKeyframe(0, duration: 0.45)
            }
        }
    }
}

/// The soft accent outline that breathes on each button a new one can replace. With Reduce Motion
/// it stays lit instead.
struct KeyboardToolbarPulse: View {
    let look: KeyboardToolbarLook
    let motion: KeyboardToolbarMotion
    @State private var isLit = false

    var body: some View {
        KeyboardToolbarTargetOutline(look: look)
            .shadow(color: look.accent.opacity(0.16), radius: 5)
            .opacity(isLit || motion.reduceMotion ? 1 : 0)
            .animation(
                motion.reduceMotion ? nil : .easeInOut(duration: 0.625).repeatForever(autoreverses: true),
                value: isLit
            )
            .onAppear { isLit = true }
            .allowsHitTesting(false)
    }
}

/// The glow that marks a space or button once: an accent outline with a soft shadow, fading in and
/// out each time `count` rises.
struct KeyboardToolbarGlow: View {
    let look: KeyboardToolbarLook
    let motion: KeyboardToolbarMotion
    let count: Int
    @State private var isLit = false

    var body: some View {
        RoundedRectangle(cornerRadius: KeyboardStyle.keyCornerRadius)
            .stroke(look.accent, lineWidth: 1.5)
            .shadow(color: look.accent, radius: 14)
            .opacity(isLit ? 0.85 : 0)
            .allowsHitTesting(false)
            .onChange(of: count, initial: true) {
                withAnimation(.easeOut(duration: motion.reduceMotion ? KeyboardToolbarMotion.reducedDuration : 0.35)) {
                    isLit = true
                } completion: {
                    withAnimation(.easeIn(duration: motion.reduceMotion ? KeyboardToolbarMotion.reducedDuration : 0.8)) {
                        isLit = false
                    }
                }
            }
    }
}
