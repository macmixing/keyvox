import Testing

struct KeyboardToolbarSlotPlanTests {
    @Test func defaultLayoutSitsWhereTheToolbarAlwaysHadItsButtons() {
        let plan = KeyboardToolbarSlotPlan(layout: .default, isLeftHanded: false)

        #expect(plan.singleKeySlots == [
            .settings: .one, .speak: .two, .dictionary: .three, .paragraphs: .four, .lists: .five, .capsLock: .six,
        ])
        #expect(plan.settingsSlot == .one)
        #expect(plan.vibesLeadingSlot == .seven)
        #expect(plan.vibesTrailingSlot == .eight)
        #expect(plan.microphoneLeadingSlot == .nine)
    }

    @Test func leftHandedDefaultLayoutIsMirrored() {
        let plan = KeyboardToolbarSlotPlan(layout: .default, isLeftHanded: true)

        #expect(plan.singleKeySlots == [
            .settings: .zero, .speak: .nine, .dictionary: .eight, .paragraphs: .seven, .lists: .six, .capsLock: .five,
        ])
        #expect(plan.settingsSlot == .zero)
        #expect(plan.vibesLeadingSlot == .three)
        #expect(plan.vibesTrailingSlot == .four)
        #expect(plan.microphoneLeadingSlot == .one)
    }

    @Test func buttonsSitInExactlyTheirSpacesAndGapsStayEmpty() throws {
        let layout = try #require(KeyboardToolbarLayout(startSpaces: [.speak: 0, .vibes: 2, .settings: 7]))

        let rightHanded = KeyboardToolbarSlotPlan(layout: layout, isLeftHanded: false)
        #expect(rightHanded.singleKeySlots == [.speak: .one, .settings: .eight])
        #expect(rightHanded.settingsSlot == .eight)
        #expect(rightHanded.vibesLeadingSlot == .three)
        #expect(rightHanded.vibesTrailingSlot == .four)

        let leftHanded = KeyboardToolbarSlotPlan(layout: layout, isLeftHanded: true)
        #expect(leftHanded.singleKeySlots == [.speak: .zero, .settings: .three])
        #expect(leftHanded.vibesLeadingSlot == .seven)
        #expect(leftHanded.vibesTrailingSlot == .eight)
    }

    @Test func aButtonOffTheToolbarHasNoSlot() throws {
        let layout = try #require(KeyboardToolbarLayout(startSpaces: [.settings: 0]))

        let plan = KeyboardToolbarSlotPlan(layout: layout, isLeftHanded: false)

        #expect(plan.singleKeySlots == [.settings: .one])
        #expect(plan.vibesLeadingSlot == nil)
        #expect(plan.vibesTrailingSlot == nil)
        #expect(plan.microphoneLeadingSlot == .nine)
    }

    @Test func buttonsNeverSitOnTheMicrophonesSlots() {
        for isLeftHanded in [false, true] {
            let plan = KeyboardToolbarSlotPlan(layout: .default, isLeftHanded: isLeftHanded)
            let microphone = [plan.microphoneLeadingSlot.rawValue, plan.microphoneLeadingSlot.rawValue + 1]
            let taken = plan.singleKeySlots.values.map(\.rawValue)
                + [plan.vibesLeadingSlot, plan.vibesTrailingSlot].compactMap { $0?.rawValue }

            #expect(Set(taken).count == KeyboardToolbarLayout.spaceCount)
            #expect(taken.allSatisfy { microphone.contains($0) == false })
        }
    }
}
