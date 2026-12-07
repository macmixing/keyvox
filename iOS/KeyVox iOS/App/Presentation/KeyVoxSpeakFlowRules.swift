import Foundation

enum KeyVoxSpeakFlowRules {
    /// An intro shows the Speak Anywhere steps the device shows, so a device without an Action
    /// Button leaves those steps out, including once the system reports a hinge after launch.
    static func displayedScenes(
        for mode: KeyVoxSpeakSheetView.Mode,
        isReadyForSelectedVoice: Bool,
        hasActionButton: Bool
    ) -> [KeyVoxSpeakSheetView.Scene] {
        switch mode {
        case .intro(let presentation, _, _):
            let speakAnywherePages = SpeakAnywhereSetupPage.pages(hasActionButton: hasActionButton)
            let scenes = presentation.displayedScenes.filter { scene in
                guard case .speakAnywhere(let page) = scene else { return true }
                return speakAnywherePages.contains(page)
            }

            if presentation.hidesSetupSceneWhenReady && isReadyForSelectedVoice {
                return scenes.filter { $0 != .c }
            }

            return scenes
        case .unlock:
            if isReadyForSelectedVoice {
                return [.unlock, .b]
            }

            return [.unlock, .b, .c]
        }
    }

    static func syncedSelectedScene(
        currentScene: KeyVoxSpeakSheetView.Scene,
        displayedScenes: [KeyVoxSpeakSheetView.Scene],
        mode: KeyVoxSpeakSheetView.Mode
    ) -> KeyVoxSpeakSheetView.Scene {
        guard displayedScenes.contains(currentScene) == false else {
            return currentScene
        }

        switch mode {
        case .intro(let presentation, _, _):
            if let followingScene = followingDisplayedScene(
                after: currentScene,
                in: presentation.displayedScenes,
                displayedScenes: displayedScenes
            ) {
                return followingScene
            }

            if presentation.hidesSetupSceneWhenReady, displayedScenes.contains(.b) {
                return .b
            }

            return displayedScenes.first ?? presentation.initialScene
        case .unlock:
            if displayedScenes.contains(.b) {
                return .b
            }

            return displayedScenes.first ?? .unlock
        }
    }

    /// The help sheet ends on the paste page only once iOS has asked to paste during a Speak
    /// read, since only then does KeyVox's page in Settings show Paste from Other Apps.
    static func helpPresentation(
        hasInstalledSpeakAssets: Bool,
        hasUsedKeyVoxSpeak: Bool,
        showsPastePage: Bool
    ) -> KeyVoxSpeakSheetView.IntroPresentation {
        let pasteScenes: [KeyVoxSpeakSheetView.Scene] = showsPastePage ? [.paste] : []

        if hasInstalledSpeakAssets {
            if hasUsedKeyVoxSpeak {
                return .init(
                    displayedScenes: [.b] + pasteScenes,
                    initialScene: .b,
                    sceneCTitleOverride: nil,
                    hidesSetupSceneWhenReady: false
                )
            }

            return .init(
                displayedScenes: [.a, .b] + pasteScenes,
                initialScene: .a,
                sceneCTitleOverride: nil,
                hidesSetupSceneWhenReady: false
            )
        }

        if hasUsedKeyVoxSpeak {
            return .init(
                displayedScenes: [.b, .c] + pasteScenes,
                initialScene: .b,
                sceneCTitleOverride: String(localized: "One Tap Away", comment: "Title of the KeyVox Speak intro setup page shown to people who have used Speak before but have not installed it."),
                hidesSetupSceneWhenReady: true
            )
        }

        // Help never walks through the Speak Anywhere steps; Speak settings has them.
        return .init(
            displayedScenes: [.a, .b, .c] + pasteScenes,
            initialScene: .a,
            sceneCTitleOverride: nil,
            hidesSetupSceneWhenReady: false
        )
    }

    /// The scene whose finishing action the last page uses. The Speak Anywhere steps and the
    /// paste page only add setup after Speak's own pages, so the flow finishes the way the
    /// scene before them would have, whichever of them is last. The paste page on its own
    /// has no such scene.
    static func finishingScene(
        in displayedScenes: [KeyVoxSpeakSheetView.Scene]
    ) -> KeyVoxSpeakSheetView.Scene? {
        displayedScenes.last { scene in
            switch scene {
            case .paste, .speakAnywhere:
                false
            case .a, .b, .c, .unlock, .faster:
                true
            }
        }
    }

    /// The paste page asks people to open Settings until they come back from it.
    static func showsPasteSettingsAction(
        selectedScene: KeyVoxSpeakSheetView.Scene,
        hasReturnedFromPasteSettings: Bool
    ) -> Bool {
        selectedScene == .paste && hasReturnedFromPasteSettings == false
    }

    private static func followingDisplayedScene(
        after currentScene: KeyVoxSpeakSheetView.Scene,
        in presentedScenes: [KeyVoxSpeakSheetView.Scene],
        displayedScenes: [KeyVoxSpeakSheetView.Scene]
    ) -> KeyVoxSpeakSheetView.Scene? {
        guard let currentIndex = presentedScenes.firstIndex(of: currentScene) else {
            return nil
        }

        return presentedScenes[presentedScenes.index(after: currentIndex)...]
            .first { displayedScenes.contains($0) }
    }
}
