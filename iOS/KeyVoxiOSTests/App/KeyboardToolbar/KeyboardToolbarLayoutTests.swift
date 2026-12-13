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
            .settings, .speak, .dictionary, .paragraphs, .lists, .capsLock, .vibes, .vibes, .microphone, .microphone,
        ])
    }

    @Test func leftHandedStartingLayoutIsTheDefaultsMirrorImage() {
        let layout = KeyboardToolbarLayout.starting(isLeftHanded: true)

        #expect(KeyboardToolbarLayout.starting(isLeftHanded: false) == .default)
        #expect(layout.isFull)
        #expect((0..<KeyboardToolbarLayout.spaceCount).map { layout.button(at: $0) } == [
            .microphone, .microphone, .vibes, .vibes, .capsLock, .lists, .paragraphs, .dictionary, .speak, .settings,
        ])
    }

    @Test func layoutNeedsItsRequiredButtons() {
        #expect(KeyboardToolbarLayout(startSpaces: [.speak: 0, .microphone: 8]) == nil)
        #expect(KeyboardToolbarLayout(startSpaces: [.settings: 3]) == nil)
        #expect(KeyboardToolbarLayout(startSpaces: [.settings: 3, .microphone: 0]) != nil)
    }

    @Test func layoutRejectsButtonsOutsideTheSpaces() {
        #expect(KeyboardToolbarLayout(startSpaces: [.settings: -1, .microphone: 8]) == nil)
        #expect(KeyboardToolbarLayout(startSpaces: [.settings: KeyboardToolbarLayout.spaceCount, .microphone: 0]) == nil)
        #expect(KeyboardToolbarLayout(startSpaces: [.settings: 0, .microphone: KeyboardToolbarLayout.spaceCount - 1]) == nil)
        #expect(KeyboardToolbarLayout(startSpaces: [.settings: 0, .microphone: 8, .speak: .max]) == nil)
    }

    @Test func layoutRejectsButtonsSharingASpace() {
        #expect(KeyboardToolbarLayout(startSpaces: [.settings: 2, .speak: 2, .microphone: 8]) == nil)
        #expect(KeyboardToolbarLayout(startSpaces: [.settings: 3, .vibes: 2, .microphone: 8]) == nil)
        #expect(KeyboardToolbarLayout(startSpaces: [.settings: 0, .vibes: 4, .microphone: 5]) == nil)
    }

    @Test func layoutKeepsGaps() throws {
        let layout = try layout([.settings: 5, .vibes: 1, .microphone: 8])

        #expect(layout.emptySpaces == [0, 3, 4, 6, 7])
        #expect(layout.spaces(of: .vibes) == 1..<3)
        #expect(layout.spaces(of: .speak) == nil)
        #expect(layout.isFull == false)
    }

    // MARK: Moving

    @Test func oneSpaceButtonMovesToAnEmptySpaceAndNothingElseMoves() throws {
        let start = try layout([.settings: 0, .speak: 1, .lists: 4, .microphone: 8])

        let result = try moved(start.moving(.speak, toStartSpace: 6))

        #expect(result.startSpaces == [.settings: 0, .speak: 6, .lists: 4, .microphone: 8])
    }

    @Test func oneSpaceButtonSlidesButtonsInTheWayLeftWhenMovingRight() throws {
        let result = try moved(KeyboardToolbarLayout.default.moving(.settings, toStartSpace: 4))

        #expect(result.startSpaces == [
            .speak: 0,
            .dictionary: 1,
            .paragraphs: 2,
            .lists: 3,
            .settings: 4,
            .capsLock: 5,
            .vibes: 6,
            .microphone: 8,
        ])
    }

    @Test func oneSpaceButtonSlidesButtonsInTheWayRightWhenMovingLeft() throws {
        let result = try moved(KeyboardToolbarLayout.default.moving(.capsLock, toStartSpace: 1))

        #expect(result.startSpaces == [
            .settings: 0,
            .capsLock: 1,
            .speak: 2,
            .dictionary: 3,
            .paragraphs: 4,
            .lists: 5,
            .vibes: 6,
            .microphone: 8,
        ])
    }

    @Test func movingOntoItsOwnSpaceLeavesTheButtonWhereItIs() {
        #expect(KeyboardToolbarLayout.default.moving(.speak, toStartSpace: 1) == .stays)
        #expect(KeyboardToolbarLayout.default.moving(.vibes, toStartSpace: 6) == .stays)
    }

    @Test func oneSpaceButtonSlidesTwoSpaceButtonsInBothDirections() throws {
        let pastVibes = try moved(KeyboardToolbarLayout.default.moving(.speak, toStartSpace: 7))
        #expect(pastVibes.startSpaces == [
            .settings: 0,
            .dictionary: 1,
            .paragraphs: 2,
            .lists: 3,
            .capsLock: 4,
            .vibes: 5,
            .speak: 7,
            .microphone: 8,
        ])

        let pastMic = try moved(KeyboardToolbarLayout.default.moving(.speak, toStartSpace: 9))
        #expect(pastMic.startSpaces == [
            .settings: 0,
            .dictionary: 1,
            .paragraphs: 2,
            .lists: 3,
            .capsLock: 4,
            .vibes: 5,
            .microphone: 7,
            .speak: 9,
        ])

        let start = try layout([.settings: 0, .vibes: 2, .speak: 4, .microphone: 8])
        let back = try moved(start.moving(.speak, toStartSpace: 2))
        #expect(back.startSpaces == [.settings: 0, .speak: 2, .vibes: 3, .microphone: 8])
    }

    @Test func movingPartwayAcrossATwoSpaceButtonIsRefusedAndSteppingJumpsAcrossIt() throws {
        #expect(KeyboardToolbarLayout.default.moving(.speak, toStartSpace: 6) == .refused(.twoSpaceButtonNotBeside(.vibes)))
        #expect(KeyboardToolbarLayout.default.moving(.speak, toStartSpace: 8) == .refused(.twoSpaceButtonNotBeside(.microphone)))

        let steppedRight = try #require(KeyboardToolbarLayout.default.stepping(.capsLock, by: 1))
        #expect(steppedRight.startSpaces[.vibes] == 5)
        #expect(steppedRight.startSpaces[.capsLock] == 7)

        let leftHanded = KeyboardToolbarLayout.starting(isLeftHanded: true)
        #expect(leftHanded.moving(.speak, toStartSpace: 3) == .refused(.twoSpaceButtonNotBeside(.vibes)))
        let steppedLeft = try #require(leftHanded.stepping(.capsLock, by: -1))
        #expect(steppedLeft.startSpaces[.capsLock] == 2)
        #expect(steppedLeft.startSpaces[.vibes] == 3)
    }

    @Test func dragStartSpaceHoldsSideAcrossTwoSpaceButtonsWithoutJitter() {
        let start = KeyboardToolbarLayout.default
        // Dragging Speak (1) right across Vibes (6..7) and Mic (8..9):
        #expect(start.dragStartSpace(moving: .speak, toStartSpace: 6, currentlyAt: 5) == 5)
        #expect(start.dragStartSpace(moving: .speak, toStartSpace: 7, currentlyAt: 5) == 7)
        #expect(start.dragStartSpace(moving: .speak, toStartSpace: 8, currentlyAt: 7) == 7)
        #expect(start.dragStartSpace(moving: .speak, toStartSpace: 9, currentlyAt: 7) == 9)
        // Dragging Speak back left:
        #expect(start.dragStartSpace(moving: .speak, toStartSpace: 8, currentlyAt: 9) == 9)
        #expect(start.dragStartSpace(moving: .speak, toStartSpace: 7, currentlyAt: 9) == 7)
        #expect(start.dragStartSpace(moving: .speak, toStartSpace: 6, currentlyAt: 7) == 7)
        #expect(start.dragStartSpace(moving: .speak, toStartSpace: 5, currentlyAt: 7) == 5)

        // Dragging Microphone (8..9) left across Vibes (6..7) and back right:
        #expect(start.dragStartSpace(moving: .microphone, toStartSpace: 7, currentlyAt: 8) == 8)
        #expect(start.dragStartSpace(moving: .microphone, toStartSpace: 6, currentlyAt: 8) == 6)
        #expect(start.dragStartSpace(moving: .microphone, toStartSpace: 7, currentlyAt: 6) == 6)
        #expect(start.dragStartSpace(moving: .microphone, toStartSpace: 8, currentlyAt: 6) == 8)
    }

    @Test func microphoneMovesLikeAnyTwoSpaceButton() throws {
        let stepped = try #require(KeyboardToolbarLayout.default.stepping(.microphone, by: -1))
        #expect(stepped.startSpaces[.microphone] == 6)
        #expect(stepped.startSpaces[.vibes] == 8)

        let dropped = try moved(KeyboardToolbarLayout.default.moving(.microphone, toStartSpace: 0))
        #expect(dropped.startSpaces == [
            .microphone: 0,
            .settings: 2,
            .speak: 3,
            .dictionary: 4,
            .paragraphs: 5,
            .lists: 6,
            .capsLock: 7,
            .vibes: 8,
        ])
    }

    @Test func twoSpaceButtonsSlideOutOfTheWayInBothDirections() throws {
        let start = try layout([.settings: 0, .vibes: 1, .speak: 3, .microphone: 5])

        let right = try moved(start.moving(.vibes, toStartSpace: 5))
        #expect(right.startSpaces == [.settings: 0, .speak: 2, .microphone: 3, .vibes: 5])

        #expect(start.moving(.vibes, toStartSpace: 4) == .refused(.twoSpaceButtonNotBeside(.microphone)))

        let neighbors = try layout([.settings: 0, .vibes: 3, .microphone: 5])
        let stepped = try #require(neighbors.stepping(.vibes, by: 1))
        #expect(stepped.startSpaces == [.settings: 0, .microphone: 3, .vibes: 5])
    }

    @Test func twoSpaceButtonSlidesButtonsInTheWayRightIntoTheNextSpaces() throws {
        let result = try moved(KeyboardToolbarLayout.default.moving(.vibes, toStartSpace: 1))

        #expect(result.startSpaces == [
            .settings: 0,
            .vibes: 1,
            .speak: 3,
            .dictionary: 4,
            .paragraphs: 5,
            .lists: 6,
            .capsLock: 7,
            .microphone: 8,
        ])
    }

    @Test func twoSpaceButtonMovesOverAnEmptySpaceAndAButton() throws {
        let start = try layout([.settings: 0, .speak: 3, .vibes: 6, .microphone: 8])

        let result = try moved(start.moving(.vibes, toStartSpace: 2))

        #expect(result.startSpaces == [.settings: 0, .vibes: 2, .speak: 4, .microphone: 8])
    }

    @Test func twoSpaceButtonSteppingOneSpaceTradesWithItsNeighbor() throws {
        let result = try #require(KeyboardToolbarLayout.default.stepping(.vibes, by: -1))

        #expect(result.startSpaces[.vibes] == 5)
        #expect(result.startSpaces[.capsLock] == 7)
    }

    @Test func movesStayInsideTheSpaces() {
        #expect(KeyboardToolbarLayout.default.moving(.speak, toStartSpace: -1) == .refused(.notOffered))
        #expect(KeyboardToolbarLayout.default.moving(.speak, toStartSpace: KeyboardToolbarLayout.spaceCount) == .refused(.notOffered))
        #expect(KeyboardToolbarLayout.default.moving(.microphone, toStartSpace: 9) == .refused(.notOffered))
        #expect(KeyboardToolbarLayout.default.stepping(.settings, by: -1) == nil)
        #expect(KeyboardToolbarLayout.default.stepping(.microphone, by: 1) == nil)
    }

    @Test func everyMoveKeepsTheLayoutValidAndPreservesOrder() throws {
        let gappy = try layout([.settings: 9, .vibes: 0, .lists: 3, .microphone: 5])
        let compactMic = try #require(KeyboardToolbarLayout.default.settingMicrophoneStyle(.smallCircle))
        for start in [KeyboardToolbarLayout.default, .starting(isLeftHanded: true), gappy, compactMic] {
            for button in KeyboardToolbarButton.allCases {
                guard let orig = start.startSpaces[button] else { continue }
                let buttonWidth = start.spaceCount(of: button)
                let othersBefore = start.startSpaces
                    .filter { $0.key != button }
                    .sorted { $0.value < $1.value }
                    .map(\.key)

                for target in 0...(KeyboardToolbarLayout.spaceCount - buttonWidth) {
                    let resolved = try #require(start.dragStartSpace(moving: button, toStartSpace: target, currentlyAt: orig))
                    switch start.moving(button, toStartSpace: resolved) {
                    case .moved, .stays:
                        break
                    case .refused:
                        Issue.record("dragStartSpace returned refused target \(resolved)")
                    }

                    if case let .moved(result) = start.moving(button, toStartSpace: target) {
                        #expect(
                            KeyboardToolbarLayout(
                                startSpaces: result.startSpaces,
                                microphoneStyle: result.microphoneStyle
                            ) == result
                        )
                        #expect(result.microphoneStyle == start.microphoneStyle)
                        #expect(Set(result.startSpaces.keys) == Set(start.startSpaces.keys))
                        #expect(result.startSpaces[button] == target)

                        let othersAfter = result.startSpaces
                            .filter { $0.key != button }
                            .sorted { $0.value < $1.value }
                            .map(\.key)
                        #expect(othersAfter == othersBefore)

                        for other in othersBefore {
                            let delta = result.startSpaces[other]! - start.startSpaces[other]!
                            if target > orig {
                                #expect(delta <= 0 && delta >= -buttonWidth)
                            } else {
                                #expect(delta >= 0 && delta <= buttonWidth)
                            }
                        }
                    }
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

    @Test func requiredButtonsCannotBeRemoved() {
        #expect(KeyboardToolbarLayout.default.removing(.settings) == nil)
        #expect(KeyboardToolbarLayout.default.removing(.microphone) == nil)
    }

    @Test func everyOptionalButtonCanBeRemoved() throws {
        var layout = KeyboardToolbarLayout.default
        let offDefault = KeyboardToolbarButton.allCases.filter { $0.isRequired == false && layout.contains($0) == false }
        #expect(offDefault == [.autoCapitalization, .autoCorrection, .clips])

        for button in KeyboardToolbarButton.allCases where button.isRequired == false && layout.contains(button) {
            layout = try #require(layout.removing(button))
        }
        #expect(layout.startSpaces == [.settings: 0, .microphone: 8])

        for button in offDefault {
            let placed = try #require(layout.placing(button, at: 1))
            let removed = try #require(placed.removing(button))
            #expect(removed == layout)
        }
    }

    @Test func placingPutsAButtonInExactlyTheEmptySpace() throws {
        let start = try layout([.settings: 0, .lists: 4, .microphone: 8])

        let added = try #require(start.placing(.speak, at: 6))
        #expect(added.startSpaces == [.settings: 0, .lists: 4, .speak: 6, .microphone: 8])

        let movedHere = try #require(added.placing(.lists, at: 2))
        #expect(movedHere.startSpaces == [.settings: 0, .lists: 2, .speak: 6, .microphone: 8])

        #expect(start.placing(.speak, at: 4) == nil)
        #expect(start.placing(.speak, at: KeyboardToolbarLayout.spaceCount) == nil)
    }

    @Test func twoSpaceButtonTakesTheSpaceToItsRightFirst() throws {
        let start = try layout([.settings: 0, .speak: 5, .microphone: 8])

        #expect(start.startSpace(placing: .vibes, at: 2) == 2)
        // The space to the right is taken, so it takes the one to the left.
        #expect(start.startSpace(placing: .vibes, at: 4) == 3)
        #expect(start.startSpace(placing: .vibes, at: 7) == 6)
    }

    @Test func twoSpaceButtonNeedsTwoFreeSpacesSideBySide() throws {
        let start = try layout([.settings: 0, .speak: 2, .lists: 4, .capsLock: 6, .dictionary: 7, .microphone: 8])

        for space in start.emptySpaces {
            #expect(start.placing(.vibes, at: space) == nil)
        }
    }

    @Test func twoSpaceButtonCountsItsOwnSpacesAsFreeWhenMovedHere() throws {
        let start = try layout([.settings: 0, .vibes: 2, .speak: 5, .microphone: 8])

        let result = try #require(start.placing(.vibes, at: 4))

        #expect(result.startSpaces == [.settings: 0, .vibes: 3, .speak: 5, .microphone: 8])
    }

    @Test func replacingPutsTheNewButtonInTheTappedSpace() throws {
        let start = try layout([.settings: 0, .speak: 1, .lists: 3, .capsLock: 4, .vibes: 5, .microphone: 8])

        let replaced = try #require(start.replacingButton(at: 3, with: .dictionary))

        #expect(replaced.startSpaces == [.settings: 0, .speak: 1, .dictionary: 3, .capsLock: 4, .vibes: 5, .microphone: 8])
    }

    @Test func replacingTheTwoSpaceButtonLeavesItsOtherSpaceEmpty() throws {
        let start = try #require(KeyboardToolbarLayout.default.removing(.dictionary)?.placing(.speak, at: 2))
        #expect(start.contains(.dictionary) == false)

        let replaced = try #require(start.replacingButton(at: 7, with: .dictionary))

        #expect(replaced.startSpaces[.dictionary] == 7)
        #expect(replaced.contains(.vibes) == false)
        #expect(replaced.emptySpaces.contains(6))
    }

    @Test func replacingNeverTakesARequiredButtonOrABusyButton() throws {
        let start = try layout([.settings: 0, .speak: 1, .microphone: 8])

        #expect(start.replacingButton(at: 0, with: .lists) == nil)
        #expect(start.replacingButton(at: 9, with: .lists) == nil)
        #expect(start.replacingButton(at: 1, with: .speak) == nil)
        #expect(start.replacingButton(at: 1, with: .vibes) == nil)
        #expect(start.replacingButton(at: 4, with: .lists) == nil)
    }

    // MARK: Microphone style

    @Test func shrinkingAndGrowingMicrophoneRoundTripsToTheNearerEdge() throws {
        let rightSmall = try #require(KeyboardToolbarLayout.default.settingMicrophoneStyle(.smallCircle))
        #expect(rightSmall.microphoneStyle == .smallCircle)
        #expect(rightSmall.startSpaces[.microphone] == 9)
        #expect(rightSmall.emptySpaces == [8])

        let rightSquare = try #require(rightSmall.settingMicrophoneStyle(.square))
        #expect(rightSquare.microphoneStyle == .square)
        #expect(rightSquare.startSpaces[.microphone] == 9)

        let rightLarge = try #require(rightSquare.settingMicrophoneStyle(.largeCircle))
        #expect(rightLarge == .default)

        let leftDefault = KeyboardToolbarLayout.starting(isLeftHanded: true)
        let leftSmall = try #require(leftDefault.settingMicrophoneStyle(.smallCircle))
        #expect(leftSmall.startSpaces[.microphone] == 0)
        #expect(leftSmall.emptySpaces == [1])
        #expect(leftSmall.settingMicrophoneStyle(.largeCircle) == leftDefault)
    }

    @Test func largeCircleSlidesInterveningButtonsTowardNearestEmptySpace() throws {
        // Square in the last space, Vibes next to it, empty space on Vibes' other side -> Vibes slides left.
        let vibesNextToSquare = try #require(
            KeyboardToolbarLayout(
                startSpaces: [
                    .settings: 0,
                    .speak: 1,
                    .dictionary: 2,
                    .paragraphs: 3,
                    .lists: 4,
                    .capsLock: 5,
                    .vibes: 7,
                    .microphone: 9,
                ],
                microphoneStyle: .square
            )
        )
        #expect(vibesNextToSquare.emptySpaces == [6])
        let grownFromVibes = try #require(vibesNextToSquare.settingMicrophoneStyle(.largeCircle))
        #expect(grownFromVibes == .default)

        // Multiple buttons between the microphone and the only empty space all slide together in order.
        let farEmptyLeft = try #require(
            KeyboardToolbarLayout(
                startSpaces: [
                    .settings: 0,
                    .speak: 1,
                    .dictionary: 2,
                    .paragraphs: 4,
                    .lists: 5,
                    .capsLock: 6,
                    .vibes: 7,
                    .microphone: 9,
                ],
                microphoneStyle: .smallCircle
            )
        )
        let grownLeft = try #require(farEmptyLeft.settingMicrophoneStyle(.largeCircle))
        #expect(grownLeft.microphoneStyle == .largeCircle)
        #expect(grownLeft.startSpaces == [
            .settings: 0,
            .speak: 1,
            .dictionary: 2,
            .paragraphs: 3,
            .lists: 4,
            .capsLock: 5,
            .vibes: 6,
            .microphone: 8,
        ])

        // Slides right when the empty space is only to the right of the microphone.
        let emptyRight = try #require(
            KeyboardToolbarLayout(
                startSpaces: [
                    .microphone: 0,
                    .vibes: 1,
                    .capsLock: 4,
                    .lists: 5,
                    .paragraphs: 6,
                    .dictionary: 7,
                    .speak: 8,
                    .settings: 9,
                ],
                microphoneStyle: .square
            )
        )
        let grownRight = try #require(emptyRight.settingMicrophoneStyle(.largeCircle))
        #expect(grownRight == .starting(isLeftHanded: true))
    }

    @Test func largeCirclePicksSideThatMovesFewestButtonsAndBreaksTiesByNearestEmpty() throws {
        // Left has 1 button (Vibes at 4..5, empty at 3); right has 2 buttons (lists at 7, capsLock at 8, empty at 9).
        let fewerOnLeft = try #require(
            KeyboardToolbarLayout(
                startSpaces: [
                    .settings: 0,
                    .vibes: 4,
                    .microphone: 6,
                    .lists: 7,
                    .capsLock: 8,
                ],
                microphoneStyle: .smallCircle
            )
        )
        let leftChosen = try #require(fewerOnLeft.settingMicrophoneStyle(.largeCircle))
        #expect(leftChosen.startSpaces == [
            .settings: 0,
            .vibes: 3,
            .microphone: 5,
            .lists: 7,
            .capsLock: 8,
        ])

        // Both sides move 1 button, but the empty space on the right is closer (distance 2 vs 3).
        let closerOnRight = try #require(
            KeyboardToolbarLayout(
                startSpaces: [
                    .settings: 0,
                    .vibes: 4,
                    .microphone: 6,
                    .lists: 7,
                ],
                microphoneStyle: .smallCircle
            )
        )
        let rightChosen = try #require(closerOnRight.settingMicrophoneStyle(.largeCircle))
        #expect(rightChosen.startSpaces == [
            .settings: 0,
            .vibes: 4,
            .microphone: 6,
            .lists: 8,
        ])
    }
}
