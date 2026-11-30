import KeyVoxPredictiveKeyboard
import UIKit

/// Swipe typing on the key grid.
///
/// A finger that lands on a letter key of the full letter page, while swipe typing is on and
/// nothing else holds the keys, is followed by the swipe gate (`SwipeGate`) with every sample
/// the screen reports. Until the gate makes it a swipe it is an ordinary key press, except that once
/// it has traveled far enough to look like a swipe beginning its trail shows from where it landed
/// and its key shows no popup; once the gate makes it a swipe, its key lets go, and its path is
/// handed on as a word when it lifts or another finger lands. A finger that turns out to be a tap, or that another finger's landing keeps from
/// swiping, loses its trail at once. A finger the gate leaves undecided at its lift types its key
/// when the next finger lands within the gate's window, before that finger's key, and is handed on
/// as a word when none does. While swipe typing is off the gate never runs.
extension KeyboardKeyGridView {
    /// Starts following `session` for the swipe gate when it may become a swipe.
    func beginSwipeTracking(_ session: KeyboardKeyTouchSession, for touch: UITouch, onKey keyView: KeyboardKeyView?) {
        guard allowsSwipeTyping else { return }
        let isEligible = keyView.map(isSwipeEligible) ?? false
        swipeGate.touchBegan(
            ObjectIdentifier(touch),
            at: session.location,
            time: touch.timestamp,
            pitch: Double(letterKeyPitch),
            isEligible: isEligible
        )
        if isEligible {
            session.swipePath = [SwipeTouchSample(location: session.location, timestamp: touch.timestamp)]
        }
        // Another finger landing keeps a finger whose trail shows from swiping.
        for other in touchSessions.values where other !== session && other.showsTrail && other.isSwipe == false {
            other.showsTrail = false
            other.swipePath = []
            swipeTrailView.cancel()
        }
    }

    /// Follows a moving finger the gate is watching or that is swiping. Returns true when the
    /// finger is swiping, so the move is the swipe's and not a key press's.
    func followSwipe(_ session: KeyboardKeyTouchSession, for touch: UITouch, event: UIEvent) -> Bool {
        guard allowsSwipeTyping, session.swipePath.isEmpty == false else { return false }
        let samples = (event.coalescedTouches(for: touch) ?? [touch]).map {
            SwipeTouchSample(location: $0.location(in: self), timestamp: $0.timestamp)
        }
        session.swipePath += samples
        if session.isSwipe {
            swipeTrailView.extend(with: samples)
            return true
        }
        let id = ObjectIdentifier(touch)
        let promoted = samples.contains { swipeGate.touchMoved(id, to: $0.location, time: $0.timestamp) }
        if session.showsTrail {
            swipeTrailView.extend(with: samples)
        } else if swipeGate.isTraveling(id) {
            session.showsTrail = true
            dismissPopup(ownedBy: session.keyView)
            swipeTrailView.begin(with: session.swipePath)
        }
        guard promoted else {
            // Another finger landed, so this one can no longer swipe.
            if swipeGate.isSwipe(id) == false, touchSessions.count > 1 {
                session.swipePath = []
                if session.showsTrail {
                    session.showsTrail = false
                    swipeTrailView.cancel()
                }
            }
            return false
        }
        promoteToSwipe(session)
        return true
    }

    /// Ends `session`'s chance of swiping, as when its held key's popup opens: the popup has the
    /// finger now, choosing a character, so its trail goes and its moves and lift are the popup's.
    /// The gate keeps it as a finger down that cannot swipe until it lifts, so a finger landing
    /// meanwhile cannot swipe either.
    func endSwipeCandidacy(of session: KeyboardKeyTouchSession) {
        guard session.swipePath.isEmpty == false else { return }
        session.swipePath = []
        if session.showsTrail {
            session.showsTrail = false
            swipeTrailView.cancel()
        }
        if let id = touchSessions.first(where: { $0.value === session })?.key {
            swipeGate.touchStopsSwiping(id)
        }
    }

    /// Settles a lifting finger the gate follows. Returns true when it is not a key press: a swipe,
    /// handed on as a word, or undecided, waiting on the next finger.
    func followSwipeLift(_ session: KeyboardKeyTouchSession, for touch: UITouch) -> Bool {
        guard allowsSwipeTyping else { return false }
        let id = ObjectIdentifier(touch)
        guard session.swipePath.isEmpty == false else {
            swipeGate.touchCancelled(id)
            if session.showsTrail {
                swipeTrailView.cancel()
            }
            return false
        }
        let lift = SwipeTouchSample(location: touch.location(in: self), timestamp: touch.timestamp)
        session.swipePath.append(lift)
        switch swipeGate.touchEnded(id, at: lift.location, time: lift.timestamp) {
        case .tap:
            if session.showsTrail {
                swipeTrailView.cancel()
            }
            return false
        case .swipe:
            if session === heldKeyTouchSession {
                cancelHeldKey()
            }
            endSwipe(session)
            return true
        case .undecided:
            if session === heldKeyTouchSession {
                cancelHeldKey()
            }
            // With nowhere for its word to go, as while the field is not to be read, it goes nowhere.
            guard let place = swipePlace?() else {
                swipeGate.touchCancelled(id)
                swipeTrailView.cancel()
                return true
            }
            swipeTrailView.lift()
            session.heldPlace = place
            undecidedSwipeSessions[id] = session
            let window = swipeGate.parameters.undecidedWindow
            DispatchQueue.main.asyncAfter(deadline: .now() + window) { [weak self] in
                self?.settleUndecidedSwipes(at: ProcessInfo.processInfo.systemUptime)
            }
            return true
        }
    }

    /// Hands on as words the undecided fingers no finger landed after within the gate's window by
    /// `time`; `.infinity` hands them all on, as when the user moves on to the suggestion bar.
    func settleUndecidedSwipes(at time: TimeInterval) {
        guard undecidedSwipeSessions.isEmpty == false else { return }
        for id in swipeGate.settleUndecided(at: time) {
            guard let session = undecidedSwipeSessions.removeValue(forKey: id) else { continue }
            onSwipeEnded?(session.swipePath, session.heldPlace)
        }
    }

    /// Forgets the undecided fingers, typing nothing and handing on no word, as when another field
    /// takes the keyboard.
    func dropUndecidedSwipes() {
        for id in undecidedSwipeSessions.keys {
            swipeGate.touchCancelled(id)
        }
        undecidedSwipeSessions.removeAll()
    }

    /// Types the keys of the undecided fingers a landing finger makes taps, in the order they
    /// lifted, ending the trail each lifted.
    func typeUndecidedTouches() {
        guard allowsSwipeTyping else { return }
        for id in swipeGate.settleUndecidedAsTaps() {
            guard let session = undecidedSwipeSessions.removeValue(forKey: id) else { continue }
            swipeTrailView.cancel()
            guard let kind = session.kind else { continue }
            deliver(kind, from: session)
        }
    }

    /// Hands on every swipe under way as a word, as when another finger lands.
    func endSwipes() {
        for (id, session) in touchSessions where session.isSwipe {
            touchSessions[id] = nil
            swipeGate.touchCancelled(id)
            endSwipe(session)
        }
    }

    /// Hands on `session`'s path as a word and lets its trail fade, or, with nowhere for its word
    /// to go, as while the field is not to be read, ends its trail at once.
    func endSwipe(_ session: KeyboardKeyTouchSession) {
        guard swipePlace?() != nil else {
            swipeTrailView.cancel()
            return
        }
        // Throwaway screenshot rig: the swipe becomes one through the keys of a set word, and its
        // trail stays as it was at the lift.
        if let word = UserDefaults(suiteName: KeyVoxIPCBridge.appGroupID)?.string(forKey: "ScreenshotSwipeWord"),
           let path = screenshotSwipePath(for: word) {
            swipeTrailView.cancel()
            swipeTrailView.begin(with: path)
            swipeTrailView.freeze()
            onSwipeEnded?(path, nil)
            return
        }
        swipeTrailView.lift()
        onSwipeEnded?(session.swipePath, nil)
    }

    private func screenshotSwipePath(for word: String) -> [SwipeTouchSample]? {
        let centers = word.lowercased().compactMap { letter -> CGPoint? in
            keyViews.first { keyView in
                if case let .character(value) = keyView.model.kind { return value.lowercased() == String(letter) }
                return false
            }.map { $0.convert(CGPoint(x: $0.bounds.midX, y: $0.bounds.midY), to: self) }
        }
        guard centers.count == word.count, centers.count > 1 else { return nil }
        var line: [CGPoint] = [centers[0]]
        for (a, b) in zip(centers, centers.dropFirst()) {
            let steps = max(Int(hypot(b.x - a.x, b.y - a.y) / 2), 1)
            for step in 1...steps {
                let f = CGFloat(step) / CGFloat(steps)
                line.append(CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f))
            }
        }
        // A finger rounds its corners.
        for _ in 0..<3 {
            line = line.indices.map { index in
                let low = max(index - 4, 0), high = min(index + 4, line.count - 1)
                let reach = min(index - low, high - index)
                let window = line[(index - reach)...(index + reach)]
                return CGPoint(
                    x: window.reduce(0) { $0 + $1.x } / CGFloat(window.count),
                    y: window.reduce(0) { $0 + $1.y } / CGFloat(window.count)
                )
            }
        }
        let end = ProcessInfo.processInfo.systemUptime
        let duration = 0.5
        return line.enumerated().map { index, point in
            SwipeTouchSample(location: point, timestamp: end - duration * Double(line.count - 1 - index) / Double(line.count - 1))
        }
    }

    /// Forgets every finger the gate follows, undecided ones included, and any swipe under way,
    /// typing nothing.
    func cancelSwipeTracking() {
        swipeGate.reset()
        undecidedSwipeSessions.removeAll()
        swipeTrailView.cancel()
        for session in touchSessions.values {
            session.swipePath = []
        }
        touchSessions = touchSessions.filter { $0.value.isSwipe == false }
    }

    /// Lets go of the key the finger was pressing, which then types nothing, and starts its trail.
    private func promoteToSwipe(_ session: KeyboardKeyTouchSession) {
        session.isSwipe = true
        if session === heldKeyTouchSession {
            cancelHeldKey()
        }
        if let keyView = session.keyView {
            dismissPopup(ownedBy: keyView)
            session.keyView = nil
            if touchSessions.values.contains(where: { $0.keyView === keyView }) == false {
                setVisualState(.normal, for: keyView)
            }
        }
        if session.showsTrail == false {
            session.showsTrail = true
            swipeTrailView.begin(with: session.swipePath)
        }
    }

    /// Whether a finger landing on `keyView` may become a swipe: a single letter key of the full
    /// letter page outside the emoji search, with no held key's popup or trackpad under way and
    /// VoiceOver off.
    private func isSwipeEligible(_ keyView: KeyboardKeyView) -> Bool {
        guard symbolPage == .letters, keysMode == .full, isEmojiSearch == false,
              spaceTrackpadController.isActive == false, heldKeyController.hasOpened == false,
              UIAccessibility.isVoiceOverRunning == false, letterKeyPitch > 0,
              case let .character(value) = keyView.model.kind, value.count == 1 else {
            return false
        }
        return value.first?.isLetter == true
    }
}
