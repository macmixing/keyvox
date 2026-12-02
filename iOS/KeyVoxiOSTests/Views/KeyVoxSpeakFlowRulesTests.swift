import Testing
@testable import KeyVox_iOS

struct KeyVoxSpeakFlowRulesTests {
    @Test func introFlowKeepsSetupAndPasteScenesWhenSetupMustStillBeShown() {
        let scenes = KeyVoxSpeakFlowRules.displayedScenes(
            for: .intro(
                presentation: .full,
                onTryNow: {},
                onDismiss: {}
            ),
            isReadyForSelectedVoice: false
        )

        #expect(scenes == [.a, .b, .c, .paste])
    }

    @Test func fasterIntroductionShowsFasterThenPasteScenes() {
        let presentation = KeyVoxSpeakSheetView.IntroPresentation.fasterIntroduction

        let scenes = KeyVoxSpeakFlowRules.displayedScenes(
            for: .intro(
                presentation: presentation,
                onTryNow: {},
                onDismiss: {}
            ),
            isReadyForSelectedVoice: true
        )

        #expect(scenes == [.faster, .paste])
        #expect(presentation.initialScene == .faster)
    }

    @Test func introFlowKeepsPasteSceneWhenSetupSceneIsHiddenAfterReadiness() {
        let presentation = KeyVoxSpeakFlowRules.helpPresentation(
            hasInstalledSpeakAssets: false,
            hasUsedKeyVoxSpeak: true
        )

        let scenes = KeyVoxSpeakFlowRules.displayedScenes(
            for: .intro(
                presentation: presentation,
                onTryNow: {},
                onDismiss: {}
            ),
            isReadyForSelectedVoice: true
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
            isReadyForSelectedVoice: true
        )

        #expect(scenes == [.a, .b])
    }

    @Test func unlockFlowShowsSetupSceneWhenSelectedVoiceIsNotReady() {
        let scenes = KeyVoxSpeakFlowRules.displayedScenes(
            for: .unlock(onDismiss: {}),
            isReadyForSelectedVoice: false
        )

        #expect(scenes == [.unlock, .b, .c])
    }

    @Test func unlockFlowSkipsSetupSceneWhenSelectedVoiceIsReady() {
        let scenes = KeyVoxSpeakFlowRules.displayedScenes(
            for: .unlock(onDismiss: {}),
            isReadyForSelectedVoice: true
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
            hasUsedKeyVoxSpeak: true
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
        let presentation = KeyVoxSpeakFlowRules.helpPresentation(
            hasInstalledSpeakAssets: false,
            hasUsedKeyVoxSpeak: false
        )

        #expect(presentation.displayedScenes == [.a, .b, .c, .paste])
        #expect(presentation.initialScene == .a)
        #expect(presentation.sceneCTitleOverride == nil)
        #expect(presentation.hidesSetupSceneWhenReady == false)
    }

    @Test func questionMarkFlowStartsAtSceneAWhenAssetsAreReadyButFeatureIsUnused() {
        let presentation = KeyVoxSpeakFlowRules.helpPresentation(
            hasInstalledSpeakAssets: true,
            hasUsedKeyVoxSpeak: false
        )

        #expect(presentation.displayedScenes == [.a, .b, .paste])
        #expect(presentation.initialScene == .a)
        #expect(presentation.sceneCTitleOverride == nil)
        #expect(presentation.hidesSetupSceneWhenReady == false)
    }

    @Test func questionMarkFlowStartsAtSceneBWhenAssetsAreReadyAndFeatureWasUsed() {
        let presentation = KeyVoxSpeakFlowRules.helpPresentation(
            hasInstalledSpeakAssets: true,
            hasUsedKeyVoxSpeak: true
        )

        #expect(presentation.displayedScenes == [.b, .paste])
        #expect(presentation.initialScene == .b)
        #expect(presentation.sceneCTitleOverride == nil)
        #expect(presentation.hidesSetupSceneWhenReady == false)
    }

    @Test func questionMarkFlowKeepsSetupBranchForUsedFeatureWithoutInstalledAssets() {
        let presentation = KeyVoxSpeakFlowRules.helpPresentation(
            hasInstalledSpeakAssets: false,
            hasUsedKeyVoxSpeak: true
        )

        #expect(presentation.displayedScenes == [.b, .c, .paste])
        #expect(presentation.initialScene == .b)
        #expect(presentation.sceneCTitleOverride == "One Tap Away")
        #expect(presentation.hidesSetupSceneWhenReady)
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
}
