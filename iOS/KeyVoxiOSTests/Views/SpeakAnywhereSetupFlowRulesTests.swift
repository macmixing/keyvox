import Testing
@testable import KeyVox_iOS

struct SpeakAnywhereSetupFlowRulesTests {
    @Test func theSettingsCoverShowsEveryStepInTheDictationGuidesOrderOnIPhone() {
        #expect(
            SpeakAnywhereSetupPage.pages(isPad: false) == [
                .addShortcut,
                .actionButtonIntro,
                .actionButtonSettings,
                .actionButtonShortcutOption,
                .actionButtonShortcutSelection,
                .tryIt
            ]
        )
    }

    @Test func theSettingsCoverOnlyAddsTheShortcutOnIPad() {
        #expect(SpeakAnywhereSetupPage.pages(isPad: true) == [.addShortcut])
    }

    @Test func everyStepButTheTryItPageIsAVideoPage() {
        for page in SpeakAnywhereSetupPage.allCases {
            let isVideoPage = page != .tryIt
            #expect((page.videoAsset != nil) == isVideoPage)
            #expect((page.videoAccessibilityLabel != nil) == isVideoPage)
        }
    }

    @Test func theReusedVideoPagesPlayTheDictationGuidesOwnFiles() {
        #expect(
            SpeakAnywhereSetupPage.actionButtonSettings.videoAsset?.name
                == DictationShortcutSetupPage.actionButtonSettings.videoAsset?.name
        )
        #expect(
            SpeakAnywhereSetupPage.actionButtonShortcutOption.videoAsset?.name
                == DictationShortcutSetupPage.actionButtonShortcutOption.videoAsset?.name
        )
    }

    @Test func theSpeakVideoPagesMatchTheirDictationPagesPixelSizes() {
        let pairs: [(SpeakAnywhereSetupPage, DictationShortcutSetupPage)] = [
            (.addShortcut, .addShortcut),
            (.actionButtonIntro, .actionButtonIntro),
            (.actionButtonShortcutSelection, .actionButtonShortcutSelection)
        ]

        for (speakPage, dictationPage) in pairs {
            #expect(speakPage.videoAsset?.name != dictationPage.videoAsset?.name)
            #expect(speakPage.videoAsset?.pixelWidth == dictationPage.videoAsset?.pixelWidth)
            #expect(speakPage.videoAsset?.pixelHeight == dictationPage.videoAsset?.pixelHeight)
            #expect(speakPage.videoAsset?.viewportPixelWidth == dictationPage.videoAsset?.viewportPixelWidth)
        }
    }

    @Test func addShortcutBecomesNextOnceItWasAskedFor() {
        #expect(guidedAction(for: .addShortcut) == .addShortcut)
        #expect(guidedAction(for: .addShortcut, hasRequestedShortcutInstallation: true) == .next)
        #expect(guidedAction(for: .addShortcut, hasRequestedSettings: true) == .addShortcut)
    }

    @Test func openSettingsSitsOnTheShortcutSelectionPageAndBecomesNextOnceItWasAskedFor() {
        #expect(guidedAction(for: .actionButtonShortcutSelection) == .openSettings)
        #expect(guidedAction(for: .actionButtonShortcutSelection, hasRequestedSettings: true) == .next)
        #expect(
            guidedAction(for: .actionButtonShortcutSelection, hasRequestedShortcutInstallation: true) == .openSettings
        )
    }

    @Test func theOtherGuidedStepsOnlyMoveOn() {
        for hasRequested in [false, true] {
            #expect(
                guidedAction(
                    for: .actionButtonIntro,
                    hasRequestedShortcutInstallation: hasRequested,
                    hasRequestedSettings: hasRequested
                ) == .continueToNextPage
            )
            for page in [SpeakAnywhereSetupPage.actionButtonSettings, .actionButtonShortcutOption, .tryIt] {
                #expect(
                    guidedAction(
                        for: page,
                        hasRequestedShortcutInstallation: hasRequested,
                        hasRequestedSettings: hasRequested
                    ) == .next
                )
            }
        }
    }

    @Test func theSettingsCoverOnlyOffersButtonsOnThePagesWithSomethingToDo() {
        #expect(SpeakAnywhereSetupFlowRules.referenceAction(for: .addShortcut) == .addShortcut)
        #expect(SpeakAnywhereSetupFlowRules.referenceAction(for: .actionButtonShortcutSelection) == .openSettings)
        for page in [SpeakAnywhereSetupPage.actionButtonIntro, .actionButtonSettings, .actionButtonShortcutOption, .tryIt] {
            #expect(SpeakAnywhereSetupFlowRules.referenceAction(for: page) == nil)
        }
    }

    private func guidedAction(
        for page: SpeakAnywhereSetupPage,
        hasRequestedShortcutInstallation: Bool = false,
        hasRequestedSettings: Bool = false
    ) -> SpeakAnywhereSetupFlowRules.GuidedAction {
        SpeakAnywhereSetupFlowRules.guidedAction(
            for: page,
            hasRequestedShortcutInstallation: hasRequestedShortcutInstallation,
            hasRequestedSettings: hasRequestedSettings
        )
    }
}
