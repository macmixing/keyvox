/// Which buttons the KeyVox keyboard's toolbar shows and where: the space each one starts in,
/// counted from the left. A button stays in exactly its space, and spaces may be empty. Every
/// layout holds each required button, keeps every button inside the toolbar's spaces, and has no
/// two buttons sharing a space. Shared by the KeyVox app and the keyboard extension.
nonisolated struct KeyboardToolbarLayout: Equatable, Sendable {
    /// How many equal spaces the whole toolbar is wide.
    static let spaceCount = 10

    /// The right-handed starting layout, with every space full and the microphone at the right
    /// edge.
    static let `default` = KeyboardToolbarLayout(
        validStartSpaces: [
            .settings: 0,
            .speak: 1,
            .dictionary: 2,
            .paragraphs: 3,
            .lists: 4,
            .capsLock: 5,
            .vibes: 6,
            .microphone: 8,
        ],
        microphoneStyle: .largeCircle
    )

    /// The layout a new install starts with and Reset restores: the default layout, or its mirror
    /// image, with the microphone at the left edge, for someone who uses the left-handed number pad.
    static func starting(isLeftHanded: Bool) -> KeyboardToolbarLayout {
        guard isLeftHanded else { return .default }
        return KeyboardToolbarLayout(
            validStartSpaces: Dictionary(uniqueKeysWithValues: Self.default.startSpaces.map { button, start in
                (button, spaceCount - start - button.spaceCount(microphoneStyle: .largeCircle))
            }),
            microphoneStyle: .largeCircle
        )
    }

    /// The space each button on the toolbar starts in.
    let startSpaces: [KeyboardToolbarButton: Int]

    /// The microphone button's shape and width.
    let microphoneStyle: KeyboardToolbarMicrophoneStyle

    /// The layout with each button starting in its space, or nil when that breaks a rule: a
    /// required button missing, a button outside the spaces, or two buttons sharing a space.
    init?(
        startSpaces: [KeyboardToolbarButton: Int],
        microphoneStyle: KeyboardToolbarMicrophoneStyle = .largeCircle
    ) {
        guard KeyboardToolbarButton.allCases.allSatisfy({ $0.isRequired == false || startSpaces[$0] != nil }) else {
            return nil
        }
        var taken = Set<Int>()
        for (button, start) in startSpaces {
            let width = button.spaceCount(microphoneStyle: microphoneStyle)
            guard start >= 0, start <= Self.spaceCount - width else { return nil }
            for space in start..<(start + width) {
                guard taken.insert(space).inserted else { return nil }
            }
        }
        self.startSpaces = startSpaces
        self.microphoneStyle = microphoneStyle
    }

    /// For layouts the rules already hold for.
    init(
        validStartSpaces: [KeyboardToolbarButton: Int],
        microphoneStyle: KeyboardToolbarMicrophoneStyle = .largeCircle
    ) {
        startSpaces = validStartSpaces
        self.microphoneStyle = microphoneStyle
    }

    /// Whether `space` is in the toolbar's right half: its first half of the spaces is the left
    /// half and the rest the right.
    static func isInRightHalf(space: Int) -> Bool {
        space >= spaceCount / 2
    }

    var microphoneIsOnRight: Bool {
        startSpaces[.microphone].map(Self.isInRightHalf(space:)) ?? false
    }

    func contains(_ button: KeyboardToolbarButton) -> Bool {
        startSpaces[button] != nil
    }

    /// How many of the toolbar's spaces `button` takes in this layout.
    func spaceCount(of button: KeyboardToolbarButton) -> Int {
        button.spaceCount(microphoneStyle: microphoneStyle)
    }

    /// The spaces `button` takes, or nil while it is off the toolbar.
    func spaces(of button: KeyboardToolbarButton) -> Range<Int>? {
        startSpaces[button].map { $0..<($0 + spaceCount(of: button)) }
    }

    /// The button that takes `space`, or nil when it is empty.
    func button(at space: Int) -> KeyboardToolbarButton? {
        startSpaces.first { button, start in
            (start..<(start + spaceCount(of: button))).contains(space)
        }?.key
    }

    /// The spaces no button takes, from left to right.
    var emptySpaces: [Int] {
        (0..<Self.spaceCount).filter { button(at: $0) == nil }
    }

    var isFull: Bool {
        emptySpaces.isEmpty
    }

    /// The layout with the microphone in `style`, or nil when `style` does not fit.
    /// Keeps every button where it is when the microphone's width stays the same. Shrinking from
    /// two spaces anchors to the nearer edge. Growing to two spaces slides the buttons between the
    /// microphone and the nearest empty space toward that space — moving the fewest buttons and
    /// keeping their order — and returns nil only when the toolbar has no empty space at all.
    func settingMicrophoneStyle(_ style: KeyboardToolbarMicrophoneStyle) -> KeyboardToolbarLayout? {
        guard let current = startSpaces[.microphone] else { return nil }
        let currentWidth = microphoneStyle.spaceCount
        let targetWidth = style.spaceCount
        if currentWidth == targetWidth {
            return KeyboardToolbarLayout(validStartSpaces: startSpaces, microphoneStyle: style)
        }
        if targetWidth == 1 {
            var updated = startSpaces
            updated[.microphone] = Self.isInRightHalf(space: current) ? current + 1 : current
            return KeyboardToolbarLayout(validStartSpaces: updated, microphoneStyle: style)
        }

        struct Candidate {
            let startSpaces: [KeyboardToolbarButton: Int]
            let movedCount: Int
            let distance: Int
            let isLeft: Bool
        }

        var candidates: [Candidate] = []
        if let leftEmpty = emptySpaces.last(where: { $0 < current }) {
            var updated = startSpaces
            var movedCount = 0
            for (button, start) in startSpaces where button != .microphone && start > leftEmpty && start < current {
                updated[button] = start - 1
                movedCount += 1
            }
            updated[.microphone] = current - 1
            candidates.append(Candidate(
                startSpaces: updated,
                movedCount: movedCount,
                distance: current - leftEmpty,
                isLeft: true
            ))
        }
        if let rightEmpty = emptySpaces.first(where: { $0 > current }) {
            var updated = startSpaces
            var movedCount = 0
            for (button, start) in startSpaces where button != .microphone && start > current && start < rightEmpty {
                updated[button] = start + 1
                movedCount += 1
            }
            updated[.microphone] = current
            candidates.append(Candidate(
                startSpaces: updated,
                movedCount: movedCount,
                distance: rightEmpty - current,
                isLeft: false
            ))
        }

        let prefersLeft = Self.isInRightHalf(space: current)
        guard let best = candidates.min(by: { lhs, rhs in
            if lhs.movedCount != rhs.movedCount {
                return lhs.movedCount < rhs.movedCount
            }
            if lhs.distance != rhs.distance {
                return lhs.distance < rhs.distance
            }
            return prefersLeft ? (lhs.isLeft && !rhs.isLeft) : (!lhs.isLeft && rhs.isLeft)
        }) else {
            return nil
        }

        return KeyboardToolbarLayout(validStartSpaces: best.startSpaces, microphoneStyle: style)
    }
}
