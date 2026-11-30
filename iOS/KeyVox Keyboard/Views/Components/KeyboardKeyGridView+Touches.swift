import KeyVoxPredictiveKeyboard
import UIKit

/// Multi-finger key handling.
///
/// Each finger is followed separately. A character types when its finger lifts, or as
/// soon as another finger lands (rollover), so overlapping two-thumb taps always type in
/// the order they landed. Delete repeats while held, as the system keyboard's does, even once
/// the finger slides off it; a held space bar becomes a cursor trackpad, a swipe across it, from
/// one end toward the other, switches the typing language, holding the
/// alternate-symbols key opens Compact Keys, holding a key that offers more characters, such
/// as accented letters, opens their popup, where the finger picks one, and the globe's finger is
/// the system's, which moves on to the next keyboard or, held, lists them. Where the keyboard may
/// split, two fingers spreading apart or pinching together split or join it and type nothing
/// (`KeyboardKeyGridView+Split`).
extension KeyboardKeyGridView {
    func configureTouchRouter() {
        touchRouter.onTouchesBegan = { [weak self] touches, event in
            self?.handleTouchesBegan(touches, event: event)
        }
        touchRouter.onTouchesMoved = { [weak self] touches, event in
            self?.handleTouchesMoved(touches, event: event)
        }
        touchRouter.onTouchesEnded = { [weak self] touches, event in
            self?.handleTouchesEnded(touches, event: event)
        }
        touchRouter.onTouchesCancelled = { [weak self] touches, event in
            self?.handleTouchesCancelled(touches, event: event)
        }
        addGestureRecognizer(touchRouter)
    }

    func cancelAllTouches() {
        cancelSwipeTracking()
        let hadTrackpad = spaceTrackpadController.cancel()
        trackpadOriginKeyView = nil
        compactKeysHoldController.cancel()
        deleteRepeatController.cancel()
        cancelHeldKey()
        touchSessions.removeAll()
        heldBackCharacters.removeAll()
        splitGestureDetector.suspendUntilFingersLift()
        popupOwnerKeyView = nil
        popupView.dismiss()
        if hadTrackpad {
            onSpaceTrackpadEvent?(.cancelled)
        }
    }

    private func handleTouchesBegan(_ touches: Set<UITouch>, event: UIEvent) {
        guard isKeyboardEnabled else { return }
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            let location = touch.location(in: self)
            // A finger landing types the taps it settles and ends a swipe under way, so their
            // letters and word go in before this key.
            typeUndecidedTouches()
            if beginSplitGestureWatch(for: touch) {
                holdBackPendingCharacters()
            } else {
                typeHeldBackCharacters()
                endSwipes()
                typePendingCharacters()
            }

            // A greyed-out return key takes no taps, as the system keyboard's does, and while the
            // space bar is a trackpad no other finger presses a key.
            let hitKey = keyView(at: location).flatMap {
                isEnabled($0) && spaceTrackpadController.isActive == false ? $0 : nil
            }
            let session = KeyboardKeyTouchSession(
                keyView: hitKey,
                location: location,
                timestamp: touch.timestamp
            )
            touchSessions[ObjectIdentifier(touch)] = session
            beginSwipeTracking(session, for: touch, onKey: hitKey)
            guard let hitKey else { continue }
            setVisualState(.pressed, for: hitKey)
            onKeyTouchDown?(activation(hitKey.model.kind, from: session))

            switch hitKey.model.kind {
            case .character:
                showPopup(for: hitKey)
                beginHeldKey(for: session)
            case .delete:
                var isRepeat = false
                deleteRepeatController.begin { [weak self, weak session] granularity in
                    guard let self, let session else { return false }
                    defer { isRepeat = true }
                    if case let .words(count) = granularity, self.onDeleteWords?(count) == true {
                        return true
                    }
                    return self.deliver(.delete, from: session, isRepeat: isRepeat)
                }
            case .space:
                trackpadOriginKeyView = hitKey
                trackpadActivationFeedback.prepare()
                spaceTrackpadController.begin(onSpaceKey: allowsSpaceTrackpad, location: location) { [weak self] in
                    self?.activateSpaceTrackpad()
                }
            case .alternateSymbols:
                compactKeysHoldController.begin(onCompactKeysTrigger: true) { [weak self] in
                    // Compact Keys opening means the fingers are typing, so a character held back
                    // for the split gesture goes in before the keys change.
                    self?.endSplitGestureWatchForTyping()
                    return self?.onCompactKeysRequested?() ?? false
                }
            case .nextKeyboard:
                onNextKeyboardTouch?(touch.view ?? self, event)
            default:
                break
            }
        }
    }

    private func handleTouchesMoved(_ touches: Set<UITouch>, event: UIEvent) {
        let timestamp = ProcessInfo.processInfo.systemUptime
        for touch in touches {
            guard let session = touchSessions[ObjectIdentifier(touch)] else { continue }
            let location = touch.location(in: self)
            session.location = location
            if followSplitGesture(of: touch) {
                // The fingers split or joined the keyboard, and every key they held let go.
                return
            }
            if followSwipe(session, for: touch, event: event) {
                continue
            }
            switch session.kind {
            case .delete:
                continue
            case .nextKeyboard:
                // Stays on the globe, the system's to follow into its list of keyboards.
                onNextKeyboardTouch?(touch.view ?? self, event)
            case .space:
                let update = spaceTrackpadController.update(
                    location: location,
                    isStillOnSpaceKey: spaceTrackpadController.isActive
                        || keyView(at: location)?.model.kind == .space
                )
                if spaceTrackpadController.isActive, let movementDelta = update.movementDelta {
                    onSpaceTrackpadEvent?(.moved(movementDelta, timestamp: timestamp))
                }
            case .alternateSymbols:
                compactKeysHoldController.update(
                    isStillOnCompactKeysTrigger: keyView(at: location, hitSlop: 0)?.model.kind
                        == .alternateSymbols
                )
            default:
                if session === heldKeyTouchSession, heldKeyController.hasOpened {
                    followHeldKey(to: location)
                    continue
                }
                guard session.hasTyped == false,
                      spaceTrackpadController.isActive == false,
                      let hitKey = keyView(at: location),
                      isEnabled(hitKey),
                      hitKey !== session.keyView,
                      hitKey.model.isSpecialKey == false || session.kind.map(Self.isCharacter) == false else {
                    continue
                }
                if let previousKey = session.keyView {
                    setVisualState(.normal, for: previousKey)
                }
                session.keyView = hitKey
                session.activationLocation = location
                setVisualState(.pressed, for: hitKey)
                if case .character = hitKey.model.kind {
                    // A finger whose swipe trail shows has left its first key: no popup follows it.
                    if session.showsTrail == false {
                        showPopup(for: hitKey)
                    }
                    beginHeldKey(for: session)
                } else {
                    dismissPopup(ownedBy: popupOwnerKeyView)
                    if session === heldKeyTouchSession {
                        cancelHeldKey()
                    }
                }
            }
        }
    }

    private func handleTouchesEnded(_ touches: Set<UITouch>, event: UIEvent) {
        for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
            endSplitGestureWatch(for: touch)
            guard let session = touchSessions.removeValue(forKey: ObjectIdentifier(touch)) else {
                continue
            }
            if let keyView = session.keyView, isStillPressed(keyView) == false {
                setVisualState(.normal, for: keyView)
            }
            dismissPopup(ownedBy: session.keyView)
            if followSwipeLift(session, for: touch) {
                continue
            }
            if session === heldKeyTouchSession {
                deliverHeldKey(from: session)
                continue
            }

            switch session.kind {
            case .delete:
                deleteRepeatController.cancel()
                onDeleteKeyUp?()
            case .nextKeyboard:
                onNextKeyboardTouch?(touch.view ?? self, event)
            case .alternateSymbols:
                if compactKeysHoldController.end() == false {
                    deliver(.alternateSymbols, from: session)
                }
            case .space:
                let wasTrackpadActive = spaceTrackpadController.end()
                trackpadOriginKeyView = nil
                if wasTrackpadActive {
                    updateAllKeyStates()
                    onSpaceTrackpadEvent?(.ended)
                } else if allowsSpaceLanguageSlide, isEmojiSearch == false,
                          let offset = KeyboardSpaceLanguageSlide.offset(
                              from: session.activationLocation,
                              to: touch.location(in: self),
                              spaceBarWidth: session.keyView?.bounds.width ?? 0,
                              trackpadWasActive: wasTrackpadActive
                          ) {
                    onSpaceLanguageSlide?(offset)
                } else {
                    deliver(.space, from: session)
                }
            case let .some(kind):
                guard session.hasTyped == false else { continue }
                deliver(kind, from: session)
            case .none:
                continue
            }
        }
    }

    private func handleTouchesCancelled(_ touches: Set<UITouch>, event: UIEvent) {
        for touch in touches {
            endSplitGestureWatch(for: touch)
            guard let session = touchSessions.removeValue(forKey: ObjectIdentifier(touch)) else {
                continue
            }
            if allowsSwipeTyping {
                swipeGate.touchCancelled(ObjectIdentifier(touch))
            }
            if session.isSwipe {
                swipeTrailView.cancel()
                continue
            }
            if session.showsTrail {
                swipeTrailView.cancel()
            }
            if let keyView = session.keyView, isStillPressed(keyView) == false {
                setVisualState(.normal, for: keyView)
            }
            dismissPopup(ownedBy: session.keyView)
            if session === heldKeyTouchSession {
                cancelHeldKey()
            }
            switch session.kind {
            case .delete:
                deleteRepeatController.cancel()
            case .nextKeyboard:
                onNextKeyboardTouch?(touch.view ?? self, event)
            case .alternateSymbols:
                compactKeysHoldController.cancel()
            case .space:
                let wasTrackpadActive = spaceTrackpadController.cancel()
                trackpadOriginKeyView = nil
                if wasTrackpadActive {
                    updateAllKeyStates()
                    onSpaceTrackpadEvent?(.cancelled)
                }
            default:
                break
            }
        }
    }

    /// Types every character still held down, in the order the fingers landed, before a
    /// new finger's key counts.
    private func typePendingCharacters() {
        for character in settlePendingCharacters() {
            type(character)
        }
    }

    /// Settles every character still held down as typed, in the order the fingers landed, and
    /// returns what each types: its key, or what its finger picked from a held key's popup.
    func settlePendingCharacters() -> [HeldBackCharacter] {
        let pending = touchSessions.values
            .filter(\.isPendingCharacter)
            .sorted { $0.timestamp < $1.timestamp }
        return pending.compactMap { session in
            session.hasTyped = true
            if session === heldKeyTouchSession {
                return settleHeldKey(from: session)
            }
            return session.kind.map { HeldBackCharacter(kind: $0, session: session, isHeldKeyChoice: false) }
        }
    }

    func type(_ character: HeldBackCharacter) {
        deliver(character.kind, from: character.session, isHeldKeyChoice: character.isHeldKeyChoice)
    }

    @discardableResult
    func deliver(
        _ kind: KeyboardKeyKind,
        from session: KeyboardKeyTouchSession,
        isRepeat: Bool = false,
        isHeldKeyChoice: Bool = false
    ) -> Bool {
        if case .character = kind {
            onCharacterKeyTyped?()
        }
        if allowsSwipeTyping, kind.editsText {
            swipeGate.recordTap(at: ProcessInfo.processInfo.systemUptime)
        }
        return onKeyActivated?(activation(kind, from: session, isRepeat: isRepeat, isHeldKeyChoice: isHeldKeyChoice)) ?? false
    }

    private func activation(
        _ kind: KeyboardKeyKind,
        from session: KeyboardKeyTouchSession,
        isRepeat: Bool = false,
        isHeldKeyChoice: Bool = false
    ) -> KeyboardKeyActivation {
        let place = typedPlace(of: session)
        return KeyboardKeyActivation(
            kind: kind,
            location: place.location,
            keyFrame: place.keyFrame,
            timestamp: session.timestamp,
            isRepeat: isRepeat,
            isHeldKeyChoice: isHeldKeyChoice
        )
    }

    /// Starts timing the finger on its key when the key offers characters when held.
    private func beginHeldKey(for session: KeyboardKeyTouchSession) {
        cancelHeldKey()
        // Fingers that have started to split or join the keyboard open no held key's popup.
        guard splitGestureDetector.hasStarted == false,
              let keyView = session.keyView,
              let offerKey = keyView.model.heldOfferKey,
              let offer = heldKeyController.offer(forKey: offerKey) else {
            return
        }
        heldKeyTouchSession = session
        heldKeyController.begin(followsMovement: offer.direction == .centered) { [weak self, weak keyView, weak session] in
            guard let self, let keyView, let session else { return nil }
            // A popup opening means the fingers are typing, so a character held back for the
            // split gesture goes in first, and the key offers what it shows after it: a letter
            // typed at the start of a sentence leaves this key in lowercase.
            self.endSplitGestureWatchForTyping()
            let offer = keyView.model.heldOfferKey.flatMap(self.heldKeyController.offer(forKey:)) ?? offer
            let layout = self.openHeldKeyPopup(offer, from: keyView)
            self.endSwipeCandidacy(of: session)
            return (layout, self.convert(session.location, to: self.popupContainerView ?? self))
        }
    }

    /// Shows the popup in place of the key's bubble and returns its layout.
    private func openHeldKeyPopup(_ offer: HeldKeyCharacters.Offer, from keyView: KeyboardKeyView) -> HeldKeyPopupLayout {
        let container = popupContainerView ?? self
        let isLandscape = KeyboardScreenShape.isWide(self)
        // The web endings are wider than a character, so their cells are wider than the key.
        let cellWidth = offer.direction == .centered
            ? keyView.bounds.width + KeyboardStyle.heldKeyPopupWebEndingCellWidthAddition
            : keyView.bounds.width + KeyboardStyle.keySpacing - KeyboardStyle.heldKeyPopupCellWidthReduction
        let metrics = HeldKeyPopupLayout.Metrics(
            cellWidth: cellWidth,
            cellHeight: KeyboardStyle.heldKeyPopupCellHeight,
            padding: KeyboardStyle.heldKeyPopupPadding,
            gapAboveKey: isLandscape ? KeyboardStyle.landscapeHeldKeyPopupGapAboveKey : KeyboardStyle.heldKeyPopupGapAboveKey,
            closingDistance: isLandscape
                ? KeyboardStyle.landscapeHeldKeyPopupClosingDistance
                : KeyboardStyle.heldKeyPopupClosingDistance
        )
        let layout = HeldKeyPopupLayout(
            offer: offer,
            keyFrame: keyView.convert(keyView.bounds, to: container),
            bounds: container.bounds,
            metrics: metrics
        )
        dismissPopup(ownedBy: popupOwnerKeyView)
        heldKeyPopupView.present(layout, in: container)
        onHeldKeyPopupOpened?()
        return layout
    }

    private func followHeldKey(to location: CGPoint) {
        let container = popupContainerView ?? self
        switch heldKeyController.update(location: convert(location, to: container)) {
        case .unchanged:
            break
        case let .selected(cell):
            heldKeyPopupView.select(cell)
        case .closed:
            heldKeyPopupView.dismiss()
        }
    }

    /// Types what the held key's finger picked: the key itself when the popup never opened,
    /// the character it lifted on, or nothing once it closed the popup.
    private func deliverHeldKey(from session: KeyboardKeyTouchSession) {
        if let character = settleHeldKey(from: session) {
            type(character)
        }
    }

    /// Ends the held key and returns what its finger picked: the key itself when the popup never
    /// opened, the character it was on, or nothing once it closed the popup.
    private func settleHeldKey(from session: KeyboardKeyTouchSession) -> HeldBackCharacter? {
        let outcome = heldKeyController.end()
        heldKeyTouchSession = nil
        heldKeyPopupView.dismiss()
        switch outcome {
        case .notOpened:
            return session.kind.map { HeldBackCharacter(kind: $0, session: session, isHeldKeyChoice: false) }
        case let .chose(character):
            return HeldBackCharacter(kind: .character(character), session: session, isHeldKeyChoice: true)
        case .closed:
            return nil
        }
    }

    func cancelHeldKey() {
        heldKeyController.cancel()
        heldKeyTouchSession = nil
        heldKeyPopupView.dismiss()
    }

    private func activateSpaceTrackpad() {
        guard trackpadOriginKeyView != nil else { return }
        trackpadActivationFeedback.impactOccurred()
        trackpadActivationFeedback.prepare()
        dismissPopup(ownedBy: popupOwnerKeyView)
        releaseKeysBesideTrackpad()
        updateAllKeyStates()
        onSpaceTrackpadEvent?(.began)
    }

    /// Lets go of every key other fingers were already holding, so none of them types, repeats, or
    /// opens a popup while the space bar is a trackpad; the globe's touch stays with the system.
    private func releaseKeysBesideTrackpad() {
        cancelHeldKey()
        deleteRepeatController.cancel()
        compactKeysHoldController.cancel()
        for (id, session) in touchSessions where session.kind != .space && session.kind != .nextKeyboard {
            // The swipe gate lets go of them too, or it would count them as fingers still down.
            swipeGate.touchCancelled(id)
            if session.showsTrail {
                swipeTrailView.cancel()
            }
        }
        touchSessions = touchSessions.filter { _, session in
            session.kind == .space || session.kind == .nextKeyboard
        }
    }

    func showPopup(for keyView: KeyboardKeyView) {
        // Fingers that have started to split or join the keyboard show no bubbles.
        guard splitGestureDetector.hasStarted == false,
              keyView.model.allowsPopup, let text = keyView.model.popupText else {
            dismissPopup(ownedBy: popupOwnerKeyView)
            return
        }
        popupOwnerKeyView = keyView
        popupView.present(text: text, from: keyView, in: popupContainerView ?? self)
    }

    func dismissPopup(ownedBy keyView: KeyboardKeyView?) {
        guard let keyView, keyView === popupOwnerKeyView else { return }
        popupOwnerKeyView = nil
        popupView.dismiss()
    }

    private func isStillPressed(_ keyView: KeyboardKeyView) -> Bool {
        touchSessions.values.contains { $0.keyView === keyView }
    }

    nonisolated private static func isCharacter(_ kind: KeyboardKeyKind) -> Bool {
        if case .character = kind { return true }
        return false
    }
}
