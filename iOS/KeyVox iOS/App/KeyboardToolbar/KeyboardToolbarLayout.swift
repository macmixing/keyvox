/// Which buttons the KeyVox keyboard's toolbar shows and where: the space each one starts in,
/// counted from the left. A button stays in exactly its space, and spaces may be empty. Every
/// layout holds each required button, keeps every button inside the toolbar's spaces, and has no
/// two buttons sharing a space. Shared by the KeyVox app and the keyboard extension.
nonisolated struct KeyboardToolbarLayout: Equatable, Sendable {
    /// How many equal spaces the whole toolbar is wide.
    static let spaceCount = 10

    /// The right-handed starting layout, with every space full and the microphone at the right
    /// edge.
    static let `default` = KeyboardToolbarLayout(validStartSpaces: [
        .settings: 0,
        .speak: 1,
        .dictionary: 2,
        .paragraphs: 3,
        .lists: 4,
        .capsLock: 5,
        .vibes: 6,
        .microphone: 8,
    ])

    /// The layout a new install starts with and Reset restores: the default layout, or its mirror
    /// image, with the microphone at the left edge, for someone who uses the left-handed number pad.
    static func starting(isLeftHanded: Bool) -> KeyboardToolbarLayout {
        guard isLeftHanded else { return .default }
        return KeyboardToolbarLayout(validStartSpaces: Dictionary(uniqueKeysWithValues: Self.default.startSpaces.map { button, start in
            (button, spaceCount - start - button.spaceCount)
        }))
    }

    /// The space each button on the toolbar starts in.
    let startSpaces: [KeyboardToolbarButton: Int]

    /// The layout with each button starting in its space, or nil when that breaks a rule: a
    /// required button missing, a button outside the spaces, or two buttons sharing a space.
    init?(startSpaces: [KeyboardToolbarButton: Int]) {
        guard KeyboardToolbarButton.allCases.allSatisfy({ $0.isRequired == false || startSpaces[$0] != nil }) else {
            return nil
        }
        var taken = Set<Int>()
        for (button, start) in startSpaces {
            guard start >= 0, start <= Self.spaceCount - button.spaceCount else { return nil }
            for space in start..<(start + button.spaceCount) {
                guard taken.insert(space).inserted else { return nil }
            }
        }
        self.startSpaces = startSpaces
    }

    /// For layouts the rules already hold for.
    init(validStartSpaces: [KeyboardToolbarButton: Int]) {
        startSpaces = validStartSpaces
    }

    func contains(_ button: KeyboardToolbarButton) -> Bool {
        startSpaces[button] != nil
    }

    /// The spaces `button` takes, or nil while it is off the toolbar.
    func spaces(of button: KeyboardToolbarButton) -> Range<Int>? {
        startSpaces[button].map { $0..<($0 + button.spaceCount) }
    }

    /// The button that takes `space`, or nil when it is empty.
    func button(at space: Int) -> KeyboardToolbarButton? {
        startSpaces.first { button, start in
            (start..<(start + button.spaceCount)).contains(space)
        }?.key
    }

    /// The spaces no button takes, from left to right.
    var emptySpaces: [Int] {
        (0..<Self.spaceCount).filter { button(at: $0) == nil }
    }

    var isFull: Bool {
        emptySpaces.isEmpty
    }
}
