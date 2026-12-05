import SwiftUI

/// The toolbar's row on the Toolbar screen's preview: the buttons, the microphone among them, in
/// their spaces, and the empty spaces. A tap selects a button or opens the gallery for an empty
/// space, a sideways slide lifts a button to move it, and a pull below the tray removes it; a touch
/// that starts on the row and moves up or down scrolls the page. VoiceOver reads each space as one
/// element with move and remove actions.
struct KeyboardToolbarPreviewRow: View {
    static let height: CGFloat = 52
    static let spacing: CGFloat = 4
    private static let coordinateSpace = "KeyboardToolbarPreviewRow"
    /// How far above the finger the middle of a lifted key floats.
    private static let liftedKeyRise: CGFloat = 50
    /// How far below the tray a button is pulled before letting go removes it.
    private static let removalDistance: CGFloat = 40

    @ObservedObject var editor: KeyboardToolbarEditor
    let look: KeyboardToolbarLook
    let vibe: KeyboardToolbarVibeTitle
    let motion: KeyboardToolbarMotion
    /// How far the tray reaches below the row.
    let trayDepthBelowRow: CGFloat
    /// Rises once each time the screen is entered, to nudge the leftmost button.
    let nudgeCount: Int

    @State private var drag: Drag?

    private struct Drag: Equatable {
        enum Phase {
            case following
            /// Springing into the space it was dropped on, or back home.
            case landing
            /// Shrinking away after being dropped below the tray.
            case leaving
        }

        let button: KeyboardToolbarButton
        var center: CGPoint
        var drop: KeyboardToolbarDrop
        var phase = Phase.following
    }

    var body: some View {
        GeometryReader { proxy in
            let geometry = KeyboardToolbarRowGeometry(width: proxy.size.width, height: Self.height, spacing: Self.spacing)
            ZStack(alignment: .topLeading) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { editor.tapBackground() }
                    .accessibilityHidden(true)

                emptySpaces(geometry)
                dropTarget(geometry)
                buttons(geometry)
                glow(geometry)
                liftedKey(geometry)
            }
            .coordinateSpace(.named(Self.coordinateSpace))
            // A layout from the user's other device replaces the row with a cross-fade.
            .id(editor.effects.remoteChanges)
            .transition(.opacity)
        }
        .frame(height: Self.height)
        .accessibilityElement(children: .contain)
    }

    // MARK: Empty spaces

    /// Every space keeps its outline view, shown only while the space is empty, so an outline an
    /// arrow move holds (`KeyboardToolbarEffects.heldSpaces`) disappears at once and comes back only
    /// once the moving button has arrived.
    @ViewBuilder
    private func emptySpaces(_ geometry: KeyboardToolbarRowGeometry) -> some View {
        ForEach(0..<KeyboardToolbarLayout.spaceCount, id: \.self) { space in
            let isEmpty = editor.layout.button(at: space) == nil
            let isHeld = editor.effects.heldSpaces.contains(space)
            let isShown = isEmpty && isHeld == false
            let isHighlighted = editor.isGalleryPresented && editor.highlightedSpace == space
            Button {
                editor.tapEmptySpace(space)
            } label: {
                KeyboardToolbarEmptySpace(look: look, style: isHighlighted ? .highlighted : .open)
            }
            .buttonStyle(.plain)
            .place(geometry.frame(ofColumns: space..<(space + 1)))
            .opacity(isShown ? 1 : 0)
            .animation(isHeld ? nil : .easeOut(duration: 0.22), value: isShown)
            .allowsHitTesting(isEmpty)
            .accessibilityHidden(isEmpty == false)
            .accessibilityLabel(KeyboardToolbarCopy.emptySpaceLabel(space + 1))
            .accessibilityHint(KeyboardToolbarCopy.emptySpaceHint)
        }
        if let drag, let columns = editor.layout.spaces(of: drag.button) {
            KeyboardToolbarEmptySpace(look: look, style: .vacated)
                .place(geometry.frame(ofColumns: columns))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// The outline on the empty space or spaces a dragged button would land in.
    @ViewBuilder
    private func dropTarget(_ geometry: KeyboardToolbarRowGeometry) -> some View {
        if let drag, drag.phase == .following,
           case let .startSpace(space) = drag.drop,
           let moved = editor.layout(dropping: drag.button, at: drag.drop),
           tradedButtons(to: moved, moving: drag.button).isEmpty {
            KeyboardToolbarTargetOutline(look: look)
                .place(geometry.frame(ofColumns: space..<(space + drag.button.spaceCount)))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    // MARK: Buttons

    private func buttons(_ geometry: KeyboardToolbarRowGeometry) -> some View {
        let leftmost = leftmostButton
        let wouldBe = drag.flatMap { $0.phase == .following ? editor.layout(dropping: $0.button, at: $0.drop) : nil }
        return ForEach(KeyboardToolbarButton.allCases.filter(editor.layout.contains), id: \.self) { button in
            if let columns = editor.layout.spaces(of: button) {
                let isSelected = editor.selection == button
                let isReplaceable = editor.isReplacing && button.isRequired == false
                let isHeld = editor.effects.heldButtons.contains(button)
                KeyboardToolbarKeyFace(button: button, look: look, vibe: vibe)
                    .overlay {
                        if isSelected {
                            RoundedRectangle(cornerRadius: KeyboardStyle.keyCornerRadius + 1.5)
                                .stroke(look.accent, lineWidth: 1.5)
                                .padding(-0.75)
                        }
                        if isReplaceable {
                            KeyboardToolbarPulse(look: look, motion: motion)
                        }
                    }
                    .shadow(color: .black.opacity(isSelected ? 0.25 : 0), radius: 4, y: 3)
                    .opacity(editor.isReplacing && button.isRequired ? 0.45 : 1)
                    .keyboardToolbarShake(count: editor.effects.shakes[button] ?? 0, motion: motion)
                    .keyboardToolbarNudge(count: button == leftmost ? nudgeCount : 0)
                    .offset(x: lean(of: button, toward: wouldBe))
                    .animation(.easeOut(duration: 0.18), value: wouldBe)
                    .opacity(drag?.button == button || isHeld ? 0 : 1)
                    .contentShape(Rectangle())
                    .gesture(tap(on: button, geometry))
                    .gesture(dragGesture(for: button, geometry))
                    .place(geometry.frame(ofColumns: columns))
                    // Sent elsewhere by an arrow move, it vanishes and takes its new space at once,
                    // with nothing to animate, and pops in once the moving button has arrived.
                    .transaction { transaction in
                        if isHeld {
                            transaction.animation = nil
                        }
                    }
                    .zIndex(isSelected ? 1 : 0)
                    // A button that arrives again, added, moved here, put in another's place, or sent
                    // elsewhere by an arrow move, pops in.
                    .id("\(button.rawValue)-\(editor.effects.arrivals[button] ?? 0)")
                    .transition(motion.buttonTransition)
                    .accessibilityElement()
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityLabel(accessibilityLabel(for: button))
                    .accessibilityAction {
                        editor.tapButton(button, atSpace: editor.layout.startSpaces[button] ?? 0)
                    }
                    .accessibilityActions {
                        if editor.isReplacing == false {
                            if editor.canMove(button, by: -1) {
                                Button(KeyboardToolbarCopy.moveLeftTitle) { editor.move(button, by: -1) }
                            }
                            if editor.canMove(button, by: 1) {
                                Button(KeyboardToolbarCopy.moveRightTitle) { editor.move(button, by: 1) }
                            }
                            if button.isRequired == false {
                                Button(KeyboardToolbarCopy.removeFromToolbarTitle) { editor.remove(button) }
                            }
                        }
                    }
            }
        }
    }

    /// The button furthest left.
    private var leftmostButton: KeyboardToolbarButton? {
        editor.layout.startSpaces.min { $0.value < $1.value }?.key
    }

    private func accessibilityLabel(for button: KeyboardToolbarButton) -> String {
        if let replacement = editor.replacement, button.isRequired == false {
            return KeyboardToolbarCopy.replaceLabel(button.name, with: replacement.name)
        }
        return KeyboardToolbarCopy.buttonLabel(button.name, at: editor.spaceNumbers(of: button))
    }

    /// The buttons other than `moving` that change spaces between the layout shown and `layout`.
    private func tradedButtons(to layout: KeyboardToolbarLayout, moving: KeyboardToolbarButton) -> [KeyboardToolbarButton] {
        layout.startSpaces.keys.filter { $0 != moving && layout.startSpaces[$0] != editor.layout.startSpaces[$0] }
    }

    /// How far a button leans toward the space it would trade to while another is dragged over it.
    private func lean(of button: KeyboardToolbarButton, toward layout: KeyboardToolbarLayout?) -> CGFloat {
        guard let layout, motion.reduceMotion == false,
              let current = editor.layout.startSpaces[button],
              let next = layout.startSpaces[button],
              current != next, button != drag?.button else {
            return 0
        }
        return next > current ? 3 : -3
    }

    // MARK: Gestures

    private func tap(on button: KeyboardToolbarButton, _ geometry: KeyboardToolbarRowGeometry) -> some Gesture {
        SpatialTapGesture(coordinateSpace: .named(Self.coordinateSpace)).onEnded { value in
            let tapped = geometry.column(atX: value.location.x)
            let spaces = editor.layout.spaces(of: button)
            let space = tapped.flatMap { spaces?.contains($0) == true ? $0 : nil } ?? spaces?.lowerBound ?? 0
            editor.tapButton(button, atSpace: space)
        }
    }

    private func dragGesture(for button: KeyboardToolbarButton, _ geometry: KeyboardToolbarRowGeometry) -> KeyboardToolbarDragGesture {
        KeyboardToolbarDragGesture(coordinateSpace: .named(Self.coordinateSpace)) { location in
            if drag == nil {
                guard editor.canDrag else { return }
                editor.beginDrag()
            } else if drag?.button != button || drag?.phase != .following {
                return
            }
            let drop = drop(of: button, at: location, geometry)
            let landsSomewhereNew = editor.layout(dropping: button, at: drop) != nil
            if drop != drag?.drop, landsSomewhereNew {
                editor.dragTargetChanged()
            }
            drag = Drag(
                button: button,
                center: CGPoint(x: location.x, y: location.y - Self.liftedKeyRise),
                drop: drop
            )
            editor.dragMoved(button, to: drop)
        } onEnded: { location in
            guard let lifted = drag, lifted.button == button, lifted.phase == .following else { return }
            editor.endDrag(button, at: drop(of: button, at: location, geometry))
            settle(lifted, geometry)
        }
    }

    private func drop(
        of button: KeyboardToolbarButton,
        at location: CGPoint,
        _ geometry: KeyboardToolbarRowGeometry
    ) -> KeyboardToolbarDrop {
        if location.y > Self.height + trayDepthBelowRow + Self.removalDistance {
            return .belowTray
        }
        guard button.spaceCount > 1 else {
            return geometry.column(atX: location.x).map(KeyboardToolbarDrop.startSpace) ?? .outside
        }
        // The side-by-side spaces centered under the finger.
        return geometry.leadingColumn(ofSpan: button.spaceCount, centeredAtX: location.x).map(KeyboardToolbarDrop.startSpace) ?? .outside
    }

    /// Lets the lifted key spring to where its button now is, or shrink away if it was removed.
    private func settle(_ lifted: Drag, _ geometry: KeyboardToolbarRowGeometry) {
        if let columns = editor.layout.spaces(of: lifted.button) {
            let frame = geometry.frame(ofColumns: columns)
            withAnimation(motion.move) {
                drag = Drag(button: lifted.button, center: CGPoint(x: frame.midX, y: frame.midY), drop: lifted.drop, phase: .landing)
            } completion: {
                drag = nil
            }
        } else {
            withAnimation(motion.remove) {
                drag = Drag(button: lifted.button, center: lifted.center, drop: lifted.drop, phase: .leaving)
            } completion: {
                drag = nil
            }
        }
    }

    // MARK: Lifted key and glow

    @ViewBuilder
    private func liftedKey(_ geometry: KeyboardToolbarRowGeometry) -> some View {
        if let drag {
            let size = geometry.frame(ofColumns: 0..<drag.button.spaceCount).size
            // Held below the tray, a button that can leave fades and shrinks; one that cannot stays.
            let isLeaving = drag.drop == .belowTray && drag.button.isRequired == false
            let scale: CGFloat = switch drag.phase {
            case .following: isLeaving ? 1.1 : 1.28
            case .landing: 1
            case .leaving: 0.5
            }
            KeyboardToolbarMagnifiedKey(button: drag.button, look: look, vibe: vibe, showsName: drag.phase == .following)
                .frame(width: size.width, height: size.height)
                .scaleEffect(scale)
                .opacity(drag.phase == .leaving ? 0 : (isLeaving ? 0.5 : 1))
                .position(drag.center)
                // Follows the finger with no animation, whatever else animates beside it.
                .transaction { transaction in
                    if drag.phase == .following {
                        transaction.animation = nil
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .zIndex(2)
        }
    }

    @ViewBuilder
    private func glow(_ geometry: KeyboardToolbarRowGeometry) -> some View {
        if let glow = editor.effects.glow {
            // A glow on the way of an arrow move goes out at once.
            let isHeld = editor.effects.heldSpaces.isDisjoint(with: glow.spaces) == false
            KeyboardToolbarGlow(look: look, motion: motion, count: glow.count)
                .place(geometry.frame(ofColumns: glow.spaces))
                .opacity(isHeld ? 0 : 1)
                .transaction { transaction in
                    if isHeld {
                        transaction.animation = nil
                    }
                }
                .accessibilityHidden(true)
        }
    }
}
