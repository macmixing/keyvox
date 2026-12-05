import Testing

struct KeyboardToolbarLayoutTests {
    private func layout(_ startSpaces: [KeyboardToolbarButton: Int]) throws -> KeyboardToolbarLayout {
        try #require(KeyboardToolbarLayout(startSpaces: startSpaces))
    }

    private func moved(_ outcome: KeyboardToolbarLayout.MoveOutcome) throws -> KeyboardToolbarLayout {
        guard case let .moved(layout) = outcome else {
            Issue.record("Expected the button to move, got \(outcome).")
            throw CancellationError()
        }
        return layout
    }

    // MARK: Rules every layout keeps

    @Test func defaultLayoutFillsEverySpaceInCatalogOrder() throws {
        let layout = KeyboardToolbarLayout.default

        #expect(layout.isFull)
        #expect(KeyboardToolbarLayout(startSpaces: layout.startSpaces) == layout)
        #expect((0..<KeyboardToolbarLayout.spaceCount).map { layout.button(at: $0) } == [
            .settings, .speak, .dictionary, .paragraphs, .lists, .capsLock, .vibes, .vibes,
        ])
    }

    @Test func layoutNeedsItsRequiredButton() {
        #expect(KeyboardToolbarLayout(startSpaces: [.speak: 0]) == nil)
        #expect(KeyboardToolbarLayout(startSpaces: [.settings: 3]) != nil)
    }

    @Test func layoutRejectsButtonsOutsideTheSpaces() {
        #expect(KeyboardToolbarLayout(startSpaces: [.settings: -1]) == nil)
        #expect(KeyboardToolbarLayout(startSpaces: [.settings: KeyboardToolbarLayout.spaceCount]) == nil)
        #expect(KeyboardToolbarLayout(startSpaces: [.settings: 0, .vibes: KeyboardToolbarLayout.spaceCount - 1]) == nil)
        #expect(KeyboardToolbarLayout(startSpaces: [.settings: 0, .speak: .max]) == nil)
    }

    @Test func layoutRejectsButtonsSharingASpace() {
        #expect(KeyboardToolbarLayout(startSpaces: [.settings: 2, .speak: 2]) == nil)
        #expect(KeyboardToolbarLayout(startSpaces: [.settings: 3, .vibes: 2]) == nil)
    }

    @Test func layoutKeepsGaps() throws {
        let layout = try layout([.settings: 5, .vibes: 1])

        #expect(layout.emptySpaces == [0, 3, 4, 6, 7])
        #expect(layout.spaces(of: .vibes) == 1..<3)
        #expect(layout.spaces(of: .speak) == nil)
        #expect(layout.isFull == false)
    }

    // MARK: Moving

    @Test func oneSpaceButtonMovesToAnEmptySpaceAndNothingElseMoves() throws {
        let start = try layout([.settings: 0, .speak: 1, .lists: 4])

        let result = try moved(start.moving(.speak, toStartSpace: 6))

        #expect(result.startSpaces == [.settings: 0, .speak: 6, .lists: 4])
    }

    @Test func oneSpaceButtonsTradePlaces() throws {
        let result = try moved(KeyboardToolbarLayout.default.moving(.settings, toStartSpace: 4))

        #expect(result.startSpaces[.settings] == 4)
        #expect(result.startSpaces[.lists] == 0)
        #expect(result.startSpaces.filter { $0.key != .settings && $0.key != .lists }
            == KeyboardToolbarLayout.default.startSpaces.filter { $0.key != .settings && $0.key != .lists })
    }

    @Test func movingOntoItsOwnSpaceLeavesTheButtonWhereItIs() {
        #expect(KeyboardToolbarLayout.default.moving(.speak, toStartSpace: 1) == .stays)
        #expect(KeyboardToolbarLayout.default.moving(.vibes, toStartSpace: 6) == .stays)
    }

    @Test func oneSpaceButtonAndItsTwoSpaceNeighborChangeSides() throws {
        let fromEitherHalf = try [6, 7].map { try moved(KeyboardToolbarLayout.default.moving(.capsLock, toStartSpace: $0)) }

        for result in fromEitherHalf {
            #expect(result.startSpaces[.vibes] == 5)
            #expect(result.startSpaces[.capsLock] == 7)
        }

        let start = try layout([.settings: 0, .vibes: 2, .speak: 4])
        let back = try moved(start.moving(.speak, toStartSpace: 2))
        #expect(back.startSpaces == [.settings: 0, .speak: 2, .vibes: 3])
    }

    @Test func oneSpaceButtonCannotTradeWithATwoSpaceButtonThatIsNotBesideIt() {
        #expect(KeyboardToolbarLayout.default.moving(.speak, toStartSpace: 6) == .refused(.twoSpaceButtonNotBeside(.vibes)))
        #expect(KeyboardToolbarLayout.default.moving(.speak, toStartSpace: 7) == .refused(.twoSpaceButtonNotBeside(.vibes)))
    }

    @Test func twoSpaceButtonSendsWhatWasThereToTheSpacesItLeftInOrder() throws {
        let result = try moved(KeyboardToolbarLayout.default.moving(.vibes, toStartSpace: 1))

        #expect(result.startSpaces[.vibes] == 1)
        #expect(result.startSpaces[.speak] == 6)
        #expect(result.startSpaces[.dictionary] == 7)
        #expect(result.startSpaces[.settings] == 0)
    }

    @Test func twoSpaceButtonMovesOverAnEmptySpaceAndAButton() throws {
        let start = try layout([.settings: 0, .speak: 3, .vibes: 6])

        let result = try moved(start.moving(.vibes, toStartSpace: 2))

        #expect(result.startSpaces == [.settings: 0, .vibes: 2, .speak: 7])
    }

    @Test func twoSpaceButtonSteppingOneSpaceTradesWithItsNeighbor() throws {
        let result = try #require(KeyboardToolbarLayout.default.stepping(.vibes, by: -1))

        #expect(result.startSpaces[.vibes] == 5)
        #expect(result.startSpaces[.capsLock] == 7)
    }

    @Test func movesStayInsideTheSpaces() {
        #expect(KeyboardToolbarLayout.default.moving(.speak, toStartSpace: -1) == .refused(.notOffered))
        #expect(KeyboardToolbarLayout.default.moving(.speak, toStartSpace: KeyboardToolbarLayout.spaceCount) == .refused(.notOffered))
        #expect(KeyboardToolbarLayout.default.moving(.vibes, toStartSpace: 7) == .refused(.notOffered))
        #expect(KeyboardToolbarLayout.default.stepping(.settings, by: -1) == nil)
        #expect(KeyboardToolbarLayout.default.stepping(.vibes, by: 1) == nil)
    }

    @Test func everyMoveKeepsTheLayoutValid() {
        for button in KeyboardToolbarButton.allCases {
            for target in 0..<KeyboardToolbarLayout.spaceCount {
                if case let .moved(result) = KeyboardToolbarLayout.default.moving(button, toStartSpace: target) {
                    #expect(KeyboardToolbarLayout(startSpaces: result.startSpaces) == result)
                    #expect(Set(result.startSpaces.keys) == Set(KeyboardToolbarLayout.default.startSpaces.keys))
                }
            }
        }
    }

    // MARK: Adding, removing, replacing

    @Test func removingLeavesEveryOtherButtonInItsSpace() throws {
        let result = try #require(KeyboardToolbarLayout.default.removing(.dictionary))

        #expect(result.emptySpaces == [2])
        #expect(result.startSpaces[.paragraphs] == 3)
        #expect(result.removing(.dictionary) == nil)
    }

    @Test func requiredButtonCannotBeRemoved() {
        #expect(KeyboardToolbarLayout.default.removing(.settings) == nil)
    }

    @Test func everyOptionalButtonCanBeRemoved() throws {
        var layout = KeyboardToolbarLayout.default
        for button in KeyboardToolbarButton.allCases where button.isRequired == false {
            layout = try #require(layout.removing(button))
        }

        #expect(layout.startSpaces == [.settings: 0])
    }

    @Test func placingPutsAButtonInExactlyTheEmptySpace() throws {
        let start = try layout([.settings: 0, .lists: 4])

        let added = try #require(start.placing(.speak, at: 6))
        #expect(added.startSpaces == [.settings: 0, .lists: 4, .speak: 6])

        let movedHere = try #require(added.placing(.lists, at: 2))
        #expect(movedHere.startSpaces == [.settings: 0, .lists: 2, .speak: 6])

        #expect(start.placing(.speak, at: 4) == nil)
        #expect(start.placing(.speak, at: KeyboardToolbarLayout.spaceCount) == nil)
    }

    @Test func twoSpaceButtonTakesTheSpaceTowardTheMicrophoneFirst() throws {
        let start = try layout([.settings: 0, .speak: 5])

        #expect(start.startSpace(placing: .vibes, at: 2) == 2)
        // The space toward the microphone is taken, so it takes the one on the other side.
        #expect(start.startSpace(placing: .vibes, at: 4) == 3)
        #expect(start.startSpace(placing: .vibes, at: 7) == 6)
    }

    @Test func twoSpaceButtonNeedsTwoFreeSpacesSideBySide() throws {
        let start = try layout([.settings: 0, .speak: 2, .lists: 4, .capsLock: 6, .dictionary: 7])

        for space in start.emptySpaces {
            #expect(start.placing(.vibes, at: space) == nil)
        }
    }

    @Test func twoSpaceButtonCountsItsOwnSpacesAsFreeWhenMovedHere() throws {
        let start = try layout([.settings: 0, .vibes: 2, .speak: 5])

        let result = try #require(start.placing(.vibes, at: 4))

        #expect(result.startSpaces == [.settings: 0, .vibes: 3, .speak: 5])
    }

    @Test func replacingPutsTheNewButtonInTheTappedSpace() throws {
        let start = try layout([.settings: 0, .speak: 1, .lists: 3, .capsLock: 4, .vibes: 5])

        let replaced = try #require(start.replacingButton(at: 3, with: .dictionary))

        #expect(replaced.startSpaces == [.settings: 0, .speak: 1, .dictionary: 3, .capsLock: 4, .vibes: 5])
    }

    @Test func replacingTheTwoSpaceButtonLeavesItsOtherSpaceEmpty() throws {
        let start = try #require(KeyboardToolbarLayout.default.removing(.dictionary)?.placing(.speak, at: 2))
        #expect(start.contains(.dictionary) == false)

        let replaced = try #require(start.replacingButton(at: 7, with: .dictionary))

        #expect(replaced.startSpaces[.dictionary] == 7)
        #expect(replaced.contains(.vibes) == false)
        #expect(replaced.emptySpaces.contains(6))
    }

    @Test func replacingNeverTakesTheRequiredButtonOrABusyButton() throws {
        let start = try layout([.settings: 0, .speak: 1])

        #expect(start.replacingButton(at: 0, with: .lists) == nil)
        #expect(start.replacingButton(at: 1, with: .speak) == nil)
        #expect(start.replacingButton(at: 1, with: .vibes) == nil)
        #expect(start.replacingButton(at: 4, with: .lists) == nil)
    }
}
