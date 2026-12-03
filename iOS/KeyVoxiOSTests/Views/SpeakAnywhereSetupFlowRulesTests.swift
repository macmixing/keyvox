import Testing
@testable import KeyVox_iOS

struct SpeakAnywhereSetupFlowRulesTests {
    @Test func theSettingsCoverShowsEveryStepInTheDictationGuidesOrderWithAnActionButton() {
        #expect(
            SpeakAnywhereSetupPage.pages(hasActionButton: true) == [
                .shortcutIntro,
                .addShortcut,
                .actionButtonIntro,
                .actionButtonSettings,
                .actionButtonShortcutOption,
                .actionButtonShortcutSelection,
                .tryIt
            ]
        )
    }

    @Test func withoutAnActionButtonTheSettingsCoverGoesFromAddingTheShortcutToTryingIt() {
        #expect(SpeakAnywhereSetupPage.pages(hasActionButton: false) == [.shortcutIntro, .addShortcut, .tryIt])
    }

    @Test func theTryItPageShowsOnEveryDevice() {
        #expect(SpeakAnywhereSetupPage.tryIt.isActionButtonPage == false)
        for isPad in [false, true] {
            for hasHinge in [false, true] {
                let hasActionButton = AppActionButtonPresence.hasActionButton(isPad: isPad, hasHinge: hasHinge)
                #expect(SpeakAnywhereSetupPage.pages(hasActionButton: hasActionButton).last == .tryIt)
            }
        }
    }

    @Test func aHingeDeviceSkipsTheActionButtonSteps() {
        let hasActionButton = AppActionButtonPresence.hasActionButton(isPad: false, hasHinge: true)

        #expect(
            SpeakAnywhereSetupPage.pages(hasActionButton: hasActionButton)
                == SpeakAnywhereSetupPage.pages(hasActionButton: false)
        )
    }

    @Test func aGuideOnAnActionButtonStepMovesOnToTryItWhenTheStepIsHidden() {
        for page in SpeakAnywhereSetupPage.allCases where page.isActionButtonPage {
            #expect(page.shownPage(hasActionButton: false) == .tryIt)
            #expect(page.shownPage(hasActionButton: true) == page)
        }
        for page in SpeakAnywhereSetupPage.allCases where page.isActionButtonPage == false {
            #expect(page.shownPage(hasActionButton: false) == page)
        }
    }

    @Test func everyStepButTheTryItPageHasAVideoAndOnlyTheStepVideosHaveWords() {
        for page in SpeakAnywhereSetupPage.allCases {
            #expect((page.videoAsset != nil) == (page != .tryIt))
            #expect((page.videoAccessibilityLabel != nil) == (page != .tryIt && page != .shortcutIntro))
        }
    }

    @Test func theReusedVideoPagesPlayTheDictationGuidesOwnFiles() {
        #expect(
            SpeakAnywhereSetupPage.shortcutIntro.videoAsset?.name
                == DictationShortcutSetupPage.shortcutIntro.videoAsset?.name
        )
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
            for page in [SpeakAnywhereSetupPage.shortcutIntro, .actionButtonIntro] {
                #expect(
                    guidedAction(
                        for: page,
                        hasRequestedShortcutInstallation: hasRequested,
                        hasRequestedSettings: hasRequested
                    ) == .continueToNextPage
                )
            }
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
        for page in [SpeakAnywhereSetupPage.shortcutIntro, .actionButtonIntro, .actionButtonSettings, .actionButtonShortcutOption, .tryIt] {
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
