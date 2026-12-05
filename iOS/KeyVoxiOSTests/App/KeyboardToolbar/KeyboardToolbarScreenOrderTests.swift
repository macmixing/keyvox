import Testing

struct KeyboardToolbarScreenOrderTests {
    private let rightHanded = KeyboardToolbarScreenOrder(isLeftHanded: false)
    private let leftHanded = KeyboardToolbarScreenOrder(isLeftHanded: true)

    /// The button, or nil for an empty space or the microphone, in each column left to right.
    private func columns(of layout: KeyboardToolbarLayout, _ order: KeyboardToolbarScreenOrder) -> [KeyboardToolbarButton?] {
        (0..<KeyboardToolbarLayout.columnCount).map { column in
            order.space(atColumn: column).flatMap(layout.button(at:))
        }
    }

    @Test func rightHandedDefaultReadsInCatalogOrderWithTheMicrophoneLast() {
        #expect(columns(of: .default, rightHanded) == [
            .settings, .speak, .dictionary, .paragraphs, .lists, .capsLock, .vibes, .vibes, nil, nil,
        ])
        #expect(rightHanded.microphoneColumns == 8..<10)
    }

    @Test func leftHandedLayoutIsTheMirrorImage() {
        #expect(columns(of: .default, leftHanded) == [
            nil, nil, .vibes, .vibes, .capsLock, .lists, .paragraphs, .dictionary, .speak, .settings,
        ])
        #expect(leftHanded.microphoneColumns == 0..<2)
        #expect(columns(of: .default, leftHanded) == columns(of: .default, rightHanded).reversed())
    }

    @Test func aButtonsColumnsAgreeWithTheSpacesItTakes() throws {
        let layout = try #require(KeyboardToolbarLayout(startSpaces: [.settings: 3, .vibes: 5, .speak: 0]))

        for order in [rightHanded, leftHanded] {
            for button in layout.startSpaces.keys {
                let columns = try #require(order.columns(of: button, in: layout))
                #expect(columns.count == button.spaceCount)
                #expect(columns.allSatisfy { order.space(atColumn: $0).flatMap(layout.button(at:)) == button })
                #expect(order.startSpace(ofLeadingColumn: columns.lowerBound, spaceCount: button.spaceCount) == layout.startSpaces[button])
            }
        }
        #expect(leftHanded.columns(of: .vibes, in: layout) == 3..<5)
        #expect(rightHanded.columns(of: .lists, in: layout) == nil)
    }

    @Test func everySpaceHasItsOwnColumnOffTheMicrophone() {
        for order in [rightHanded, leftHanded] {
            let columns = (0..<KeyboardToolbarLayout.spaceCount).map(order.column(ofSpace:))
            #expect(Set(columns).count == KeyboardToolbarLayout.spaceCount)
            #expect(columns.allSatisfy { order.microphoneColumns.contains($0) == false })
            for (space, column) in columns.enumerated() {
                #expect(order.space(atColumn: column) == space)
            }
            #expect(order.microphoneColumns.allSatisfy { order.space(atColumn: $0) == nil })
        }
        #expect(rightHanded.space(atColumn: -1) == nil)
        #expect(leftHanded.space(atColumn: KeyboardToolbarLayout.columnCount) == nil)
    }

    @Test func spaceNumbersCountFromTheLeftOnScreen() {
        #expect((0..<KeyboardToolbarLayout.spaceCount).map(rightHanded.number(ofSpace:)) == Array(1...8))
        #expect((0..<KeyboardToolbarLayout.spaceCount).map(leftHanded.number(ofSpace:)) == Array((1...8).reversed()))
        for order in [rightHanded, leftHanded] {
            let leftToRight = (0..<KeyboardToolbarLayout.spaceCount).sorted { order.column(ofSpace: $0) < order.column(ofSpace: $1) }
            #expect(leftToRight.map(order.number(ofSpace:)) == Array(1...8))
        }
    }

    @Test func leftAndRightAlwaysMeanLeftAndRightOnScreen() throws {
        let layout = try #require(KeyboardToolbarLayout(startSpaces: [.settings: 3]))

        for order in [rightHanded, leftHanded] {
            let column = try #require(order.columns(of: .settings, in: layout)).lowerBound
            let left = try #require(layout.stepping(.settings, by: order.spaceStep(.left)))
            let right = try #require(layout.stepping(.settings, by: order.spaceStep(.right)))
            #expect(order.columns(of: .settings, in: left)?.lowerBound == column - 1)
            #expect(order.columns(of: .settings, in: right)?.lowerBound == column + 1)
        }
    }

    @Test func firstEmptySpaceIsTheLeftmostOnScreen() throws {
        let layout = try #require(KeyboardToolbarLayout(startSpaces: [.settings: 0, .speak: 4]))

        #expect(rightHanded.firstEmptySpace(in: layout) == 1)
        #expect(leftHanded.firstEmptySpace(in: layout) == 7)
        #expect(rightHanded.firstEmptySpace(in: .default) == nil)
    }
}
