import Testing

struct KeyboardToolbarSlotPlanTests {
    @Test func defaultLayoutSitsWhereTheToolbarAlwaysHadItsButtons() {
        let plan = KeyboardToolbarSlotPlan(layout: .default)

        #expect(plan.singleKeySlots == [
            .settings: .one, .speak: .two, .dictionary: .three, .paragraphs: .four, .lists: .five, .capsLock: .six,
        ])
        #expect(plan.settingsSlot == .one)
        #expect(plan.vibesLeadingSlot == .seven)
        #expect(plan.vibesTrailingSlot == .eight)
        #expect(plan.microphoneLeadingSlot == .nine)
    }

    @Test func buttonsSitInExactlyTheirSpacesAndGapsStayEmpty() throws {
        let layout = try #require(KeyboardToolbarLayout(startSpaces: [.speak: 0, .vibes: 2, .microphone: 5, .settings: 7]))

        let plan = KeyboardToolbarSlotPlan(layout: layout)

        #expect(plan.singleKeySlots == [.speak: .one, .settings: .eight])
        #expect(plan.settingsSlot == .eight)
        #expect(plan.vibesLeadingSlot == .three)
        #expect(plan.vibesTrailingSlot == .four)
        #expect(plan.microphoneLeadingSlot == .six)
    }

    @Test func aButtonOffTheToolbarHasNoSlot() throws {
        let layout = try #require(KeyboardToolbarLayout(startSpaces: [.settings: 0, .microphone: 8]))

        let plan = KeyboardToolbarSlotPlan(layout: layout)

        #expect(plan.singleKeySlots == [.settings: .one])
        #expect(plan.vibesLeadingSlot == nil)
        #expect(plan.vibesTrailingSlot == nil)
        #expect(plan.microphoneLeadingSlot == .nine)
    }

    @Test func buttonsNeverSitOnTheMicrophonesSlots() {
        for isLeftHanded in [false, true] {
            let plan = KeyboardToolbarSlotPlan(layout: .starting(isLeftHanded: isLeftHanded))
            let microphone = [plan.microphoneLeadingSlot.rawValue, plan.microphoneTrailingSlot.rawValue]
            let taken = plan.singleKeySlots.values.map(\.rawValue)
                + [plan.vibesLeadingSlot, plan.vibesTrailingSlot].compactMap { $0?.rawValue }

            #expect(Set(taken + microphone).count == KeyboardToolbarLayout.spaceCount)
            #expect(taken.allSatisfy { microphone.contains($0) == false })
        }
    }

    @Test func compactMicrophoneStylesTakeOneSlotAndStayOutOfSingleKeySlots() throws {
        for style in [KeyboardToolbarMicrophoneStyle.smallCircle, .square] {
            let layout = try #require(KeyboardToolbarLayout.default.settingMicrophoneStyle(style))
            let plan = KeyboardToolbarSlotPlan(layout: layout)

            #expect(plan.microphoneStyle == style)
            #expect(plan.microphoneLeadingSlot == .zero)
            #expect(plan.microphoneTrailingSlot == .zero)
            #expect(plan.singleKeySlots[.microphone] == nil)
        }
    }

    @Test func typingTogglesTakeSingleKeySlotsWhenPlaced() throws {
        let layout = try #require(
            KeyboardToolbarLayout(startSpaces: [
                .settings: 0,
                .autoCapitalization: 2,
                .autoCorrection: 5,
                .microphone: 8,
            ])
        )

        let plan = KeyboardToolbarSlotPlan(layout: layout)

        #expect(plan.singleKeySlots == [
            .settings: .one,
            .autoCapitalization: .three,
            .autoCorrection: .six,
        ])
    }

    @Test func clipsTakesASingleKeySlotWhenPlaced() throws {
        let layout = try #require(
            KeyboardToolbarLayout(startSpaces: [
                .settings: 0,
                .clips: 4,
                .microphone: 8,
            ])
        )

        let plan = KeyboardToolbarSlotPlan(layout: layout)

        #expect(plan.singleKeySlots == [
            .settings: .one,
            .clips: .five,
        ])
    }
}
