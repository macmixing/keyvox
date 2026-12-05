import SwiftUI

/// The toolbar's row on the Toolbar screen's preview: the buttons in their spaces, the empty
/// spaces, and the microphone at its edge, for the current hand setting. A tap selects a button or
/// opens the gallery for an empty space, a slide lifts a button to move it, and a pull below the
/// tray removes it. VoiceOver reads each space as one element with move and remove actions.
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
    /// Rises once, the first time the screen ever appears, to nudge the leftmost button.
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
                microphone(geometry)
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

    private var order: KeyboardToolbarScreenOrder { editor.screenOrder }

    // MARK: Empty spaces

    @ViewBuilder
    private func emptySpaces(_ geometry: KeyboardToolbarRowGeometry) -> some View {
        ForEach(editor.layout.emptySpaces, id: \.self) { space in
            let isHighlighted = editor.isGalleryPresented && editor.highlightedSpace == space
            Button {
                editor.tapEmptySpace(space)
            } label: {
                KeyboardToolbarEmptySpace(look: look, style: isHighlighted ? .highlighted : .open)
            }
            .buttonStyle(.plain)
            .place(geometry.frame(ofColumns: order.columns(ofStartSpace: space, spaceCount: 1)))
            .transition(.opacity.animation(.easeOut(duration: 0.22)))
            .accessibilityLabel(KeyboardToolbarCopy.emptySpaceLabel(order.number(ofSpace: space)))
            .accessibilityHint(KeyboardToolbarCopy.emptySpaceHint)
        }
        if let drag, let columns = order.columns(of: drag.button, in: editor.layout) {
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
                .place(geometry.frame(ofColumns: order.columns(ofStartSpace: space, spaceCount: drag.button.spaceCount)))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    // MARK: Microphone

    private func microphone(_ geometry: KeyboardToolbarRowGeometry) -> some View {
        KeyboardToolbarMicrophoneFace(look: look, showsLock: true)
            .keyboardToolbarSqueeze(count: editor.effects.microphoneSqueezes)
            .opacity(editor.isReplacing ? 0.45 : 1)
            .contentShape(Rectangle())
            .onTapGesture { editor.touchMicrophone() }
            .simultaneousGesture(
                DragGesture(minimumDistance: 6).onEnded { _ in editor.touchMicrophone() }
            )
            .place(geometry.frame(ofColumns: order.microphoneColumns))
            .accessibilityElement()
            .accessibilityLabel(KeyboardToolbarCopy.microphoneLabel)
    }

    // MARK: Buttons

    private func buttons(_ geometry: KeyboardToolbarRowGeometry) -> some View {
        let leftmost = leftmostButton
        let wouldBe = drag.flatMap { $0.phase == .following ? editor.layout(dropping: $0.button, at: $0.drop) : nil }
        return ForEach(KeyboardToolbarButton.allCases.filter(editor.layout.contains), id: \.self) { button in
            if let columns = order.columns(of: button, in: editor.layout) {
                let isSelected = editor.selection == button
                let isReplaceable = editor.isReplacing && button.isRequired == false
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
                    .opacity(drag?.button == button ? 0 : 1)
                    .contentShape(Rectangle())
                    .gesture(tap(on: button, geometry))
                    .simultaneousGesture(dragGesture(for: button, geometry))
                    .place(geometry.frame(ofColumns: columns))
                    .zIndex(isSelected ? 1 : 0)
                    // A button that arrives again, added, moved here, or put in another's place, pops in.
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
                            if editor.canMove(button, .left) {
                                Button(KeyboardToolbarCopy.moveLeftTitle) { editor.move(button, .left) }
                            }
                            if editor.canMove(button, .right) {
                                Button(KeyboardToolbarCopy.moveRightTitle) { editor.move(button, .right) }
                            }
                            if button.isRequired == false {
                                Button(KeyboardToolbarCopy.removeFromToolbarTitle) { editor.remove(button) }
                            }
                        }
                    }
            }
        }
    }

    /// The button furthest left on screen.
    private var leftmostButton: KeyboardToolbarButton? {
        editor.layout.startSpaces.keys.min {
            (order.columns(of: $0, in: editor.layout)?.lowerBound ?? 0) < (order.columns(of: $1, in: editor.layout)?.lowerBound ?? 0)
        }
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
              let current = order.columns(of: button, in: editor.layout)?.lowerBound,
              let next = order.columns(of: button, in: layout)?.lowerBound,
              current != next, button != drag?.button else {
            return 0
        }
        return next > current ? 3 : -3
    }

    // MARK: Gestures

    private func tap(on button: KeyboardToolbarButton, _ geometry: KeyboardToolbarRowGeometry) -> some Gesture {
        SpatialTapGesture(coordinateSpace: .named(Self.coordinateSpace)).onEnded { value in
            let tapped = geometry.column(atX: value.location.x).flatMap(order.space(atColumn:))
            let spaces = editor.layout.spaces(of: button)
            let space = tapped.flatMap { spaces?.contains($0) == true ? $0 : nil } ?? spaces?.lowerBound ?? 0
            editor.tapButton(button, atSpace: space)
        }
    }

    private func dragGesture(for button: KeyboardToolbarButton, _ geometry: KeyboardToolbarRowGeometry) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named(Self.coordinateSpace))
            .onChanged { value in
                if drag == nil {
                    guard editor.canDrag else { return }
                    editor.beginDrag()
                } else if drag?.button != button || drag?.phase != .following {
                    return
                }
                let drop = drop(of: button, at: value.location, geometry)
                let landsSomewhereNew = editor.layout(dropping: button, at: drop) != nil
                if drop != drag?.drop, landsSomewhereNew {
                    editor.dragTargetChanged()
                }
                drag = Drag(
                    button: button,
                    center: CGPoint(x: value.location.x, y: value.location.y - Self.liftedKeyRise),
                    drop: drop
                )
                editor.dragMoved(button, to: drop)
            }
            .onEnded { value in
                guard let lifted = drag, lifted.button == button, lifted.phase == .following else { return }
                editor.endDrag(button, at: drop(of: button, at: value.location, geometry))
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
        guard let column = geometry.column(atX: location.x) else { return .outside }
        if order.microphoneColumns.contains(column) {
            return .microphone
        }
        guard button.spaceCount > 1 else {
            return order.space(atColumn: column).map(KeyboardToolbarDrop.startSpace) ?? .outside
        }
        // The side-by-side spaces centered under the finger, kept off the microphone's columns.
        let lowest = order.isLeftHanded ? order.microphoneColumns.upperBound : 0
        let highest = lowest + KeyboardToolbarLayout.spaceCount - button.spaceCount
        guard let centered = geometry.leadingColumn(ofSpan: button.spaceCount, centeredAtX: location.x) else {
            return .outside
        }
        let leading = min(max(centered, lowest), highest)
        return .startSpace(order.startSpace(ofLeadingColumn: leading, spaceCount: button.spaceCount))
    }

    /// Lets the lifted key spring to where its button now is, or shrink away if it was removed.
    private func settle(_ lifted: Drag, _ geometry: KeyboardToolbarRowGeometry) {
        if let columns = order.columns(of: lifted.button, in: editor.layout) {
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
            KeyboardToolbarGlow(look: look, motion: motion, count: glow.count)
                .place(geometry.frame(ofColumns: order.columns(ofStartSpace: glow.spaces.lowerBound, spaceCount: glow.spaces.count)))
                .accessibilityHidden(true)
        }
    }
}
