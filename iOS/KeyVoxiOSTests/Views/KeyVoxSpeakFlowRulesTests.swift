import Testing
@testable import KeyVox_iOS

struct KeyVoxSpeakFlowRulesTests {
    private static let phoneSpeakAnywherePages = SpeakAnywhereSetupPage.pages(hasActionButton: true)
    private static let padSpeakAnywherePages = SpeakAnywhereSetupPage.pages(hasActionButton: false)
    /// The shortcut steps through picking the shortcut, then the try-it page.
    private static let phoneSetupScenes: [KeyVoxSpeakSheetView.Scene] = [
        .speakAnywhere(.shortcutIntro),
        .speakAnywhere(.addShortcut),
        .speakAnywhere(.actionButtonIntro),
        .speakAnywhere(.actionButtonSettings),
        .speakAnywhere(.actionButtonShortcutOption),
        .speakAnywhere(.actionButtonShortcutSelection),
        .speakAnywhere(.tryIt)
    ]

    @Test func fullIntroShowsSpeakPagesThenShortcutStepsThenTryIt() {
        let presentation = KeyVoxSpeakSheetView.IntroPresentation.full(
            speakAnywherePages: Self.phoneSpeakAnywherePages
        )

        let scenes = KeyVoxSpeakFlowRules.displayedScenes(
            for: .intro(
                presentation: presentation,
                onTryNow: {},
                onDismiss: {}
            ),
            isReadyForSelectedVoice: false,
            hasActionButton: true
        )

        #expect(scenes == [.a, .b, .c] + Self.phoneSetupScenes)
        #expect(scenes.last == .speakAnywhere(.tryIt))
        #expect(presentation.initialScene == .a)
    }

    @Test func fullIntroKeepsEveryPageOnceTheVoiceIsReady() {
        let presentation = KeyVoxSpeakSheetView.IntroPresentation.full(
            speakAnywherePages: Self.phoneSpeakAnywherePages
        )

        let scenes = KeyVoxSpeakFlowRules.displayedScenes(
            for: .intro(
                presentation: presentation,
                onTryNow: {},
                onDismiss: {}
            ),
            isReadyForSelectedVoice: true,
            hasActionButton: true
        )

        #expect(scenes == [.a, .b, .c] + Self.phoneSetupScenes)
    }

    @Test func fasterIntroductionShowsFasterThenShortcutStepsThenTryIt() {
        let presentation = KeyVoxSpeakSheetView.IntroPresentation.fasterIntroduction(
            speakAnywherePages: Self.phoneSpeakAnywherePages
        )

        let scenes = KeyVoxSpeakFlowRules.displayedScenes(
            for: .intro(
                presentation: presentation,
                onTryNow: {},
                onDismiss: {}
            ),
            isReadyForSelectedVoice: true,
            hasActionButton: true
        )

        #expect(scenes == [.faster] + Self.phoneSetupScenes)
        #expect(scenes.last == .speakAnywhere(.tryIt))
        #expect(presentation.initialScene == .faster)
    }

    @Test func reinviteOpensOnFasterAndOnlyPlaysTheVoiceForPeopleNewToSpeak() {
        let neverUsed = KeyVoxSpeakSheetView.IntroPresentation.reinvite(
            hasUsedKeyVoxSpeak: false,
            speakAnywherePages: Self.phoneSpeakAnywherePages
        )
        let usedBefore = KeyVoxSpeakSheetView.IntroPresentation.reinvite(
            hasUsedKeyVoxSpeak: true,
            speakAnywherePages: Self.phoneSpeakAnywherePages
        )

        let neverUsedScenes = KeyVoxSpeakFlowRules.displayedScenes(
            for: .intro(presentation: neverUsed, onTryNow: {}, onDismiss: {}),
            isReadyForSelectedVoice: false,
            hasActionButton: true
        )
        let usedBeforeScenes = KeyVoxSpeakFlowRules.displayedScenes(
            for: .intro(presentation: usedBefore, onTryNow: {}, onDismiss: {}),
            isReadyForSelectedVoice: false,
            hasActionButton: true
        )

        #expect(neverUsedScenes == [.faster, .a, .c] + Self.phoneSetupScenes)
        #expect(usedBeforeScenes == [.faster, .c] + Self.phoneSetupScenes)
        #expect(neverUsed.initialScene == .faster)
        #expect(usedBefore.initialScene == .faster)
    }

    @Test func introsWithoutAnActionButtonAddTheShortcutThenShowTryIt() {
        let full = KeyVoxSpeakSheetView.IntroPresentation.full(
            speakAnywherePages: Self.padSpeakAnywherePages
        )
        let faster = KeyVoxSpeakSheetView.IntroPresentation.fasterIntroduction(
            speakAnywherePages: Self.padSpeakAnywherePages
        )
        let setupScenes: [KeyVoxSpeakSheetView.Scene] = [
            .speakAnywhere(.shortcutIntro),
            .speakAnywhere(.addShortcut),
            .speakAnywhere(.tryIt)
        ]

        #expect(full.displayedScenes == [.a, .b, .c] + setupScenes)
        #expect(faster.displayedScenes == [.faster] + setupScenes)
    }

    @Test func introsLeaveOutTheActionButtonStepsOnADeviceWithoutOne() {
        let hingeHasActionButton = AppActionButtonPresence.hasActionButton(isPad: false, hasHinge: true)
        let padHasActionButton = AppActionButtonPresence.hasActionButton(isPad: true, hasHinge: false)
        let presentations: [(KeyVoxSpeakSheetView.IntroPresentation, KeyVoxSpeakSheetView.IntroPresentation)] = [
            (.full, .full(speakAnywherePages: Self.padSpeakAnywherePages)),
            (.fasterIntroduction, .fasterIntroduction(speakAnywherePages: Self.padSpeakAnywherePages))
        ]

        for hasActionButton in [hingeHasActionButton, padHasActionButton] {
            for (presentation, expected) in presentations {
                let scenes = KeyVoxSpeakFlowRules.displayedScenes(
                    for: .intro(presentation: presentation, onTryNow: {}, onDismiss: {}),
                    isReadyForSelectedVoice: true,
                    hasActionButton: hasActionButton
                )

                #expect(scenes == expected.displayedScenes)
            }
        }
    }

    @Test func anIntroOnAnActionButtonStepMovesOnToTheTryItPageWhenAHingeIsReported() {
        let mode = KeyVoxSpeakSheetView.Mode.intro(presentation: .full, onTryNow: {}, onDismiss: {})
        let scenes = KeyVoxSpeakFlowRules.displayedScenes(
            for: mode,
            isReadyForSelectedVoice: true,
            hasActionButton: AppActionButtonPresence.hasActionButton(isPad: false, hasHinge: true)
        )

        for page in SpeakAnywhereSetupPage.allCases where page.isActionButtonPage {
            let scene = KeyVoxSpeakFlowRules.syncedSelectedScene(
                currentScene: .speakAnywhere(page),
                displayedScenes: scenes,
                mode: mode
            )

            #expect(scene == .speakAnywhere(.tryIt))
        }
    }

    @Test func theIntrosLeaveOutThePastePage() {
        for presentation in [
            KeyVoxSpeakSheetView.IntroPresentation.full,
            KeyVoxSpeakSheetView.IntroPresentation.fasterIntroduction
        ] {
            #expect(presentation.displayedScenes.contains(.paste) == false)
        }
    }

    @Test func thePasteSetupShowsThePastePageAlone() {
        let presentation = KeyVoxSpeakSheetView.IntroPresentation.pasteSetup
        let scenes = KeyVoxSpeakFlowRules.displayedScenes(
            for: .intro(presentation: presentation, onTryNow: {}, onDismiss: {}),
            isReadyForSelectedVoice: false,
            hasActionButton: true
        )

        #expect(scenes == [.paste])
        #expect(presentation.initialScene == .paste)
        #expect(KeyVoxSpeakFlowRules.finishingScene(in: scenes) == nil)
    }

    @Test func theIntrosCarryEveryStepForTheSheetToNarrow() {
        let pages = SpeakAnywhereSetupPage.allCases

        #expect(
            KeyVoxSpeakSheetView.IntroPresentation.full.displayedScenes
                == KeyVoxSpeakSheetView.IntroPresentation.full(speakAnywherePages: pages).displayedScenes
        )
        #expect(
            KeyVoxSpeakSheetView.IntroPresentation.fasterIntroduction.displayedScenes
                == KeyVoxSpeakSheetView.IntroPresentation.fasterIntroduction(speakAnywherePages: pages).displayedScenes
        )
    }

    @Test func helpNeverShowsSpeakAnywhereSteps() {
        for hasInstalledSpeakAssets in [false, true] {
            for hasUsedKeyVoxSpeak in [false, true] {
                let presentation = KeyVoxSpeakFlowRules.helpPresentation(
                    hasInstalledSpeakAssets: hasInstalledSpeakAssets,
                    hasUsedKeyVoxSpeak: hasUsedKeyVoxSpeak,
                    showsPastePage: true
                )

                #expect(presentation.displayedScenes.allSatisfy { scene in
                    if case .speakAnywhere = scene { return false }
                    return true
                })
            }
        }
    }

    @Test func introFlowKeepsPasteSceneWhenSetupSceneIsHiddenAfterReadiness() {
        let presentation = KeyVoxSpeakFlowRules.helpPresentation(
            hasInstalledSpeakAssets: false,
            hasUsedKeyVoxSpeak: true,
            showsPastePage: true
        )

        let scenes = KeyVoxSpeakFlowRules.displayedScenes(
            for: .intro(
                presentation: presentation,
                onTryNow: {},
                onDismiss: {}
            ),
            isReadyForSelectedVoice: true,
            hasActionButton: true
        )

        #expect(scenes == [.b, .paste])
    }

    @Test func introFlowDropsSceneCWhenPresentationHidesSetupAfterReadiness() {
        let presentation = KeyVoxSpeakSheetView.IntroPresentation(
            displayedScenes: [.a, .b, .c],
            initialScene: .a,
            sceneCTitleOverride: "One Tap Away",
            hidesSetupSceneWhenReady: true
        )

        let scenes = KeyVoxSpeakFlowRules.displayedScenes(
            for: .intro(
                presentation: presentation,
                onTryNow: {},
                onDismiss: {}
            ),
            isReadyForSelectedVoice: true,
            hasActionButton: true
        )

        #expect(scenes == [.a, .b])
    }

    @Test func unlockFlowShowsSetupSceneWhenSelectedVoiceIsNotReady() {
        let scenes = KeyVoxSpeakFlowRules.displayedScenes(
            for: .unlock(onDismiss: {}),
            isReadyForSelectedVoice: false,
            hasActionButton: true
        )

        #expect(scenes == [.unlock, .b, .c])
    }

    @Test func unlockFlowSkipsSetupSceneWhenSelectedVoiceIsReady() {
        let scenes = KeyVoxSpeakFlowRules.displayedScenes(
            for: .unlock(onDismiss: {}),
            isReadyForSelectedVoice: true,
            hasActionButton: true
        )

        #expect(scenes == [.unlock, .b])
    }

    @Test func introFlowReselectsSceneBWhenSceneCDisappears() {
        let presentation = KeyVoxSpeakSheetView.IntroPresentation(
            displayedScenes: [.b, .c],
            initialScene: .b,
            sceneCTitleOverride: "One Tap Away",
            hidesSetupSceneWhenReady: true
        )

        let scene = KeyVoxSpeakFlowRules.syncedSelectedScene(
            currentScene: .c,
            displayedScenes: [.b],
            mode: .intro(
                presentation: presentation,
                onTryNow: {},
                onDismiss: {}
            )
        )

        #expect(scene == .b)
    }

    @Test func introFlowMovesToPasteSceneWhenSceneCDisappearsBeforeIt() {
        let presentation = KeyVoxSpeakFlowRules.helpPresentation(
            hasInstalledSpeakAssets: false,
            hasUsedKeyVoxSpeak: true,
            showsPastePage: true
        )

        let scene = KeyVoxSpeakFlowRules.syncedSelectedScene(
            currentScene: .c,
            displayedScenes: [.b, .paste],
            mode: .intro(
                presentation: presentation,
                onTryNow: {},
                onDismiss: {}
            )
        )

        #expect(scene == .paste)
    }

    @Test func unlockFlowReselectsSceneBWhenSetupSceneDisappears() {
        let scene = KeyVoxSpeakFlowRules.syncedSelectedScene(
            currentScene: .c,
            displayedScenes: [.unlock, .b],
            mode: .unlock(onDismiss: {})
        )

        #expect(scene == .b)
    }

    @Test func questionMarkFlowShowsFullIntroBeforeAssetsOrUsage() {
        for showsPastePage in [false, true] {
            let presentation = KeyVoxSpeakFlowRules.helpPresentation(
                hasInstalledSpeakAssets: false,
                hasUsedKeyVoxSpeak: false,
                showsPastePage: showsPastePage
            )

            #expect(presentation.displayedScenes == [.a, .b, .c] + (showsPastePage ? [.paste] : []))
            #expect(presentation.initialScene == .a)
            #expect(presentation.sceneCTitleOverride == nil)
            #expect(presentation.hidesSetupSceneWhenReady == false)
        }
    }

    @Test func questionMarkFlowStartsAtSceneAWhenAssetsAreReadyButFeatureIsUnused() {
        for showsPastePage in [false, true] {
            let presentation = KeyVoxSpeakFlowRules.helpPresentation(
                hasInstalledSpeakAssets: true,
                hasUsedKeyVoxSpeak: false,
                showsPastePage: showsPastePage
            )

            #expect(presentation.displayedScenes == [.a, .b] + (showsPastePage ? [.paste] : []))
            #expect(presentation.initialScene == .a)
            #expect(presentation.sceneCTitleOverride == nil)
            #expect(presentation.hidesSetupSceneWhenReady == false)
        }
    }

    @Test func questionMarkFlowStartsAtSceneBWhenAssetsAreReadyAndFeatureWasUsed() {
        for showsPastePage in [false, true] {
            let presentation = KeyVoxSpeakFlowRules.helpPresentation(
                hasInstalledSpeakAssets: true,
                hasUsedKeyVoxSpeak: true,
                showsPastePage: showsPastePage
            )

            #expect(presentation.displayedScenes == [.b] + (showsPastePage ? [.paste] : []))
            #expect(presentation.initialScene == .b)
            #expect(presentation.sceneCTitleOverride == nil)
            #expect(presentation.hidesSetupSceneWhenReady == false)
        }
    }

    @Test func questionMarkFlowKeepsSetupBranchForUsedFeatureWithoutInstalledAssets() {
        for showsPastePage in [false, true] {
            let presentation = KeyVoxSpeakFlowRules.helpPresentation(
                hasInstalledSpeakAssets: false,
                hasUsedKeyVoxSpeak: true,
                showsPastePage: showsPastePage
            )

            #expect(presentation.displayedScenes == [.b, .c] + (showsPastePage ? [.paste] : []))
            #expect(presentation.initialScene == .b)
            #expect(presentation.sceneCTitleOverride == "One Tap Away")
            #expect(presentation.hidesSetupSceneWhenReady)
        }
    }

    @Test func pastePageAsksToOpenSettingsUntilPeopleReturn() {
        #expect(KeyVoxSpeakFlowRules.showsPasteSettingsAction(selectedScene: .paste, hasReturnedFromPasteSettings: false))
        #expect(KeyVoxSpeakFlowRules.showsPasteSettingsAction(selectedScene: .paste, hasReturnedFromPasteSettings: true) == false)
        #expect(KeyVoxSpeakFlowRules.showsPasteSettingsAction(selectedScene: .c, hasReturnedFromPasteSettings: false) == false)
    }

    @Test func pastePageFinishesTheWayTheSceneBeforeItWould() {
        #expect(KeyVoxSpeakFlowRules.finishingScene(in: [.a, .b, .c, .paste]) == .c)
        #expect(KeyVoxSpeakFlowRules.finishingScene(in: [.b, .paste]) == .b)
        #expect(KeyVoxSpeakFlowRules.finishingScene(in: [.faster, .paste]) == .faster)
        #expect(KeyVoxSpeakFlowRules.finishingScene(in: [.unlock, .b, .c]) == .c)
    }

    @Test func speakAnywhereStepsFinishTheWayTheSceneBeforeThemWould() {
        #expect(KeyVoxSpeakFlowRules.finishingScene(in: [.a, .b, .c] + Self.phoneSetupScenes) == .c)
        #expect(KeyVoxSpeakFlowRules.finishingScene(in: [.faster] + Self.phoneSetupScenes) == .faster)
        #expect(KeyVoxSpeakFlowRules.finishingScene(in: [.faster, .speakAnywhere(.shortcutIntro), .speakAnywhere(.addShortcut), .paste]) == .faster)
    }
}
