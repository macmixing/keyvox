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
                buttons(geometry)
                glow(geometry)
                liftedKey(geometry)
            }
            // While a button is dragged, the others slide to where letting go would put them, and
            // the outlines of the spaces that open and close grow and shrink with them.
            .animation(motion.move, value: dragPreview)
            .coordinateSpace(.named(Self.coordinateSpace))
            // A layout from the user's other device replaces the row with a cross-fade.
            .id(editor.effects.remoteChanges)
            .transition(.opacity)
        }
        .frame(height: Self.height)
        .accessibilityElement(children: .contain)
    }

    // MARK: Drag preview

    /// What a drag shows while the button is held: which button, and the layout letting go would give.
    private struct DragPreview: Equatable {
        let button: KeyboardToolbarButton
        let layout: KeyboardToolbarLayout?
    }

    private var dragPreview: DragPreview? {
        guard let drag, drag.phase == .following else { return nil }
        return DragPreview(button: drag.button, layout: editor.layout(dropping: drag.button, at: drag.drop))
    }

    /// The layout the row shows: where letting go of a held button would put every button, or else
    /// the layout itself.
    private var shownLayout: KeyboardToolbarLayout {
        dragPreview?.layout ?? editor.layout
    }

    // MARK: Empty spaces

    /// Every space keeps its outline, shown while no button shows in it, the dragged button's
    /// spaces included, so that it grows out from its middle or squeezes in toward it as its space
    /// opens or closes, and never appears or goes at once. Over the outlines, each empty space is a
    /// button of its own, with nothing to see, that opens the gallery and reads to VoiceOver.
    @ViewBuilder
    private func emptySpaces(_ geometry: KeyboardToolbarRowGeometry) -> some View {
        let shown = shownLayout
        let held = dragPreview?.button
        ForEach(0..<KeyboardToolbarLayout.spaceCount, id: \.self) { space in
            let occupant = shown.button(at: space)
            // The held button's own spaces stay open until it is let go, then close as it lands.
            let isShown = occupant == nil || (held != nil && occupant == held)
            // A space a drag opens is drawn without a plus, since no button can be added to it.
            let style: KeyboardToolbarEmptySpace.Style = if editor.layout.button(at: space) != nil {
                .vacated
            } else if editor.isGalleryPresented && editor.highlightedSpace == space {
                .highlighted
            } else {
                .open
            }
            KeyboardToolbarEmptySpace(look: look, style: style)
                .keyboardToolbarOutlineReveal(isShown: isShown, motion: motion)
                .place(geometry.frame(ofColumns: space..<(space + 1)))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        ForEach(editor.layout.emptySpaces, id: \.self) { space in
            Button {
                editor.tapEmptySpace(space)
            } label: {
                Color.clear
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(drag == nil)
            .place(geometry.frame(ofColumns: space..<(space + 1)))
            .accessibilityLabel(KeyboardToolbarCopy.emptySpaceLabel(space + 1))
            .accessibilityHint(KeyboardToolbarCopy.emptySpaceHint)
        }
    }

    // MARK: Buttons

    private func buttons(_ geometry: KeyboardToolbarRowGeometry) -> some View {
        let shown = shownLayout
        return ForEach(KeyboardToolbarButton.allCases.filter(editor.layout.contains), id: \.self) { button in
            if let columns = shown.spaces(of: button) {
                let isSelected = editor.selection == button
                let isReplaceable = editor.isReplacing && button.isRequired == false
                KeyboardToolbarKeyFace(button: button, look: look, vibe: vibe, microphoneStyle: shown.microphoneStyle)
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
                    // The key fills are see-through, so each key sits on the tray's own color: it
                    // looks as it does on the tray, and no key sliding under it shows through.
                    .background(look.backdrop)
                    .opacity(editor.isReplacing && button.isRequired ? 0.45 : 1)
                    .keyboardToolbarShake(count: editor.effects.shakes[button] ?? 0, motion: motion)
                    .keyboardToolbarNudge(count: editor.effects.nudges[button] ?? 0)
                    .opacity(drag?.button == button ? 0 : 1)
                    .contentShape(Rectangle())
                    .gesture(tap(on: button, geometry))
                    .gesture(dragGesture(for: button, geometry))
                    .place(geometry.frame(ofColumns: columns))
                    .zIndex(button == editor.effects.arrowMovingButton ? 2 : (isSelected ? 1 : 0))
                    // A button that arrives again, added, moved here, or put in another's place, pops in.
                    .id("\(button.rawValue)-\(editor.effects.arrivals[button] ?? 0)")
                    .transition(motion.buttonTransition)
                    .accessibilityElement()
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityLabel(accessibilityLabel(for: button))
                    // In a guided visit's replacement, a button that always stays says so.
                    .accessibilityHint(
                        editor.isReplacementGuided && button.isRequired
                            ? KeyboardToolbarCopy.staysOnToolbar(button.name)
                            : ""
                    )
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

    private func accessibilityLabel(for button: KeyboardToolbarButton) -> String {
        if let replacement = editor.replacement, button.isRequired == false {
            return KeyboardToolbarCopy.replaceLabel(button.name, with: replacement.name)
        }
        return KeyboardToolbarCopy.buttonLabel(button.name, at: editor.spaceNumbers(of: button))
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
            let isStarting = drag == nil
            if isStarting {
                guard editor.canDrag else { return }
                editor.beginDrag()
            } else if drag?.button != button || drag?.phase != .following {
                return
            }
            let drop = drop(of: button, at: location, geometry)
            let changedSlot = drop != drag?.drop
            if changedSlot, case .startSpace = drop, (isStarting == false || editor.layout(dropping: button, at: drop) != nil) {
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
        let span = editor.layout.spaceCount(of: button)
        let rawSpace: Int? = if span > 1 {
            // The side-by-side spaces centered under the finger.
            geometry.leadingColumn(ofSpan: span, centeredAtX: location.x)
        } else {
            geometry.column(atX: location.x)
        }
        guard let rawSpace else { return .outside }
        let shownStart = shownLayout.startSpaces[button] ?? editor.layout.startSpaces[button] ?? rawSpace
        let resolved = editor.layout.dragStartSpace(
            moving: button,
            toStartSpace: rawSpace,
            currentlyAt: shownStart
        ) ?? rawSpace
        return .startSpace(resolved)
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
            let size = geometry.frame(ofColumns: 0..<editor.layout.spaceCount(of: drag.button)).size
            // Held below the tray, a button that can leave fades and shrinks; one that cannot stays.
            let isLeaving = drag.drop == .belowTray && drag.button.isRequired == false
            let scale: CGFloat = switch drag.phase {
            case .following: isLeaving ? 1.1 : 1.28
            case .landing: 1
            case .leaving: 0.5
            }
            KeyboardToolbarMagnifiedKey(
                button: drag.button,
                look: look,
                vibe: vibe,
                microphoneStyle: editor.layout.microphoneStyle,
                showsName: drag.phase == .following
            )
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
            KeyboardToolbarGlow(look: look, motion: motion, count: glow.count)
                .place(geometry.frame(ofColumns: glow.spaces))
                .accessibilityHidden(true)
        }
    }
}
