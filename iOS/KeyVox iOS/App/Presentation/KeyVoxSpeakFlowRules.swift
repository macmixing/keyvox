import Foundation

enum KeyVoxSpeakFlowRules {
    static func displayedScenes(
        for mode: KeyVoxSpeakSheetView.Mode,
        isReadyForSelectedVoice: Bool
    ) -> [KeyVoxSpeakSheetView.Scene] {
        switch mode {
        case .intro(let presentation, _, _):
            if presentation.hidesSetupSceneWhenReady && isReadyForSelectedVoice {
                return presentation.displayedScenes.filter { $0 != .c }
            }

            return presentation.displayedScenes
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

    static func helpPresentation(
        hasInstalledSpeakAssets: Bool,
        hasUsedKeyVoxSpeak: Bool
    ) -> KeyVoxSpeakSheetView.IntroPresentation {
        if hasInstalledSpeakAssets {
            if hasUsedKeyVoxSpeak {
                return .init(
                    displayedScenes: [.b, .paste],
                    initialScene: .b,
                    sceneCTitleOverride: nil,
                    hidesSetupSceneWhenReady: false
                )
            }

            return .init(
                displayedScenes: [.a, .b, .paste],
                initialScene: .a,
                sceneCTitleOverride: nil,
                hidesSetupSceneWhenReady: false
            )
        }

        if hasUsedKeyVoxSpeak {
            return .init(
                displayedScenes: [.b, .c, .paste],
                initialScene: .b,
                sceneCTitleOverride: String(localized: "One Tap Away", comment: "Title of the KeyVox Speak intro setup page shown to people who have used Speak before but have not installed it."),
                hidesSetupSceneWhenReady: true
            )
        }

        return .full
    }

    /// The scene whose finishing action the last page uses. The paste page only adds a
    /// Settings step, so the flow finishes the way the scene before it would have.
    static func finishingScene(
        in displayedScenes: [KeyVoxSpeakSheetView.Scene]
    ) -> KeyVoxSpeakSheetView.Scene? {
        displayedScenes.last { $0 != .paste }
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
