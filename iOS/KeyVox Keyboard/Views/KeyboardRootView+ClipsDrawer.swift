import UIKit

/// Opening and closing the Clips drawer, which lies beneath the keys: the keys turn away in a
/// wave to show it (`KeyboardKeyGridView+DrawerFlip`), the drawer showing where the wave has
/// passed (`KeyboardDrawerWaveReveal`), and turn back over it when it closes. The wave starts on
/// the side of the toolbar the Clips button is on, by the rule the microphone goes by
/// (`KeyboardToolbarLayout.isInRightHalf`): from the left for a button in the left half, so
/// closing ends on the right, and from the right for one in the right half, so closing ends on
/// the left.
extension KeyboardRootView {
    /// Shows the drawer as `isOpen` says. The keys flip (`flipsKeys`) while the keyboard is on
    /// screen and keeps its keys' layout; otherwise the drawer and the keys change places at once.
    func applyClipsDrawer(isOpen: Bool, flipsKeys: Bool) {
        guard isOpen != isClipsDrawerOpen else { return }
        isClipsDrawerOpen = isOpen
        let animated = flipsKeys && window != nil
        let direction = clipsDrawerWaveDirection
        let reduceMotion = UIAccessibility.isReduceMotionEnabled

        if isOpen {
            clipsDrawerView.isHidden = false
            if animated {
                layoutIfNeeded()
                clipsDrawerReveal.run(
                    shows: true,
                    direction: direction,
                    delay: KeyboardKeyFlipWave.flipOutDuration / 2,
                    duration: KeyboardKeyFlipWave.spread,
                    reduceMotion: reduceMotion,
                    onEnd: {}
                )
            } else {
                clipsDrawerReveal.finish()
            }
            keyGridView.turnKeysAway(direction: direction, animated: animated) { [weak self] in
                guard let self, self.isClipsDrawerOpen else { return }
                self.clipsDrawerHidesKeys = true
                self.keyGridView.isContentHidden = true
            }
        } else {
            clipsDrawerHidesKeys = false
            keyGridView.isContentHidden = emojiPageView.isHidden == false
            keyGridView.turnKeysBack(direction: direction, animated: animated)
            let putAway = { [weak self] in
                guard let self, self.isClipsDrawerOpen == false else { return }
                self.clipsDrawerView.isHidden = true
                self.clipsDrawerView.clear()
            }
            guard animated else {
                clipsDrawerReveal.finish()
                putAway()
                return
            }
            clipsDrawerReveal.run(
                shows: false,
                direction: direction,
                delay: KeyboardKeyFlipWave.flipInDuration / 2,
                duration: KeyboardKeyFlipWave.spread,
                reduceMotion: reduceMotion,
                onEnd: putAway
            )
        }
    }

    /// Closes the drawer at once, with no flip, as when the keyboard goes away.
    func closeClipsDrawerAtOnce() {
        applyClipsDrawer(isOpen: false, flipsKeys: false)
    }

    /// Which way the wave runs: away from the half of the toolbar the Clips button is in.
    private var clipsDrawerWaveDirection: KeyboardKeyFlipWave.Direction {
        guard let space = toolbarLayout.startSpaces[.clips], KeyboardToolbarLayout.isInRightHalf(space: space) else {
            return .leftToRight
        }
        return .rightToLeft
    }
}
