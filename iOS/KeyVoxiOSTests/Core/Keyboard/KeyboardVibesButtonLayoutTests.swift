import KeyVoxStyleRewrite
import Testing
import UIKit

@MainActor
struct KeyboardVibesButtonLayoutTests {
    @Test func crossingTheSplitKeepsTheNormalWidthOnTheMicrophonesHalf() throws {
        let height = KeyboardKeysMode.full.keyboardHeight(isLandscape: true, display: .openFoldable)
        let keyboard = KeyboardRootView(frame: CGRect(
            x: 0, y: 0, width: KeyboardSplitGeometry.Measured.keysSpan + 2 * KeyboardStyle.horizontalPadding, height: height
        ))

        func placeVibes(at start: Int, microphone: Int, split: KeyboardSplitState) throws -> CGRect {
            let layout = try #require(KeyboardToolbarLayout(startSpaces: [
                .settings: 0, .vibes: start, .microphone: microphone,
            ]))
            keyboard.apply(
                state: .idle, symbolPage: .letters, keysMode: .full, isLandscape: true,
                display: .openFoldable, displayZoom: .none, split: split, splitGesture: nil,
                offersPredictions: false, showsRescuedDictation: false, isCapsLockEnabled: false,
                isDictationCapsApplied: false, isDictationCapsUppercase: false,
                displayedVibeTitle: "", displayedVibeStyle: .none, isDisplayedVibeApplied: false,
                isVibesAvailable: true, isAutoParagraphsEnabled: false, isListFormattingEnabled: false,
                isAutoCapitalizationEnabled: false, isAutoCorrectionEnabled: false,
                isLeftHandedLayoutEnabled: false, toolbarLayout: layout, toolbarMode: .branded,
                emojiPanel: .closed, isClipsDrawerOpen: false, flipsKeysForClipsDrawer: false,
                showsEmojiKey: false, showsNextKeyboardKey: false,
                fieldKeys: .standard, isReturnKeyEnabled: true, hasCompletedOnboarding: true,
                isTrackpadModeActive: false
            )
            keyboard.layoutIfNeeded()
            return keyboard.vibesButton.frame
        }

        func slot(_ slot: KeyboardTopRowAccessorySlot) throws -> CGRect {
            let view = try #require(keyboard.keyGridView.topRowKeyView(for: slot))
            return view.convert(view.bounds, to: keyboard)
        }

        let normal = try placeVibes(at: 2, microphone: 8, split: .split)
        let first = try slot(.three)
        let last = try slot(.four)
        #expect(abs(normal.minX - first.minX) < 1)
        #expect(abs(normal.maxX - last.maxX) < 1)

        let left = try placeVibes(at: 4, microphone: 2, split: .split)
        let fifth = try slot(.five)
        let sixth = try slot(.six)
        #expect(abs(left.width - normal.width) < 1)
        #expect(abs(left.minX - fifth.minX) < 1)
        #expect(left.maxX > fifth.maxX && left.maxX < sixth.minX)

        let right = try placeVibes(at: 4, microphone: 8, split: .split)
        #expect(abs(right.width - normal.width) < 1)
        #expect(abs(right.maxX - sixth.maxX) < 1)
        #expect(right.minX > fifth.maxX && right.minX < sixth.minX)

        let joined = try placeVibes(at: 4, microphone: 8, split: .joined)
        let joinedFifth = try slot(.five)
        let joinedSixth = try slot(.six)
        #expect(abs(joined.minX - joinedFifth.minX) < 1)
        #expect(abs(joined.maxX - joinedSixth.maxX) < 1)
    }
}
