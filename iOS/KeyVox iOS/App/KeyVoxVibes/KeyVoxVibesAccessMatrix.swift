import KeyVoxStyleRewrite

struct KeyVoxVibesAccessMatrix: Equatable {
    enum ModelState: Equatable {
        case missing
        case installed
    }

    enum MainCardContent: Equatable {
        case downloadRequired
        case selectedVibe(StyleRewriteStyle)
    }

    enum CardControl: Equatable {
        case tryNow
        case download
        case change
    }

    enum CardAction: Equatable {
        case openIntroFlow
        case openModelSetup
        case openVibeSelector
    }

    let mainCardContent: MainCardContent
    let cardControl: CardControl
    let cardAction: CardAction

    var showsVibeSelector: Bool {
        cardControl == .change
    }

    var displayedSelectedVibe: StyleRewriteStyle {
        if case .selectedVibe(let style) = mainCardContent {
            return style
        }

        return .none
    }

    /// Someone who has not started with Vibes gets the whole introduction before the download;
    /// anyone else goes straight to the download.
    static func resolve(
        modelState: ModelState,
        hasInteractedWithVibes: Bool,
        selectedVibe: StyleRewriteStyle
    ) -> KeyVoxVibesAccessMatrix {
        switch (modelState, hasInteractedWithVibes) {
        case (.missing, false):
            return KeyVoxVibesAccessMatrix(
                mainCardContent: .downloadRequired,
                cardControl: .tryNow,
                cardAction: .openIntroFlow
            )
        case (.missing, true):
            return KeyVoxVibesAccessMatrix(
                mainCardContent: .downloadRequired,
                cardControl: .download,
                cardAction: .openModelSetup
            )
        case (.installed, _):
            return KeyVoxVibesAccessMatrix(
                mainCardContent: .selectedVibe(selectedVibe),
                cardControl: .change,
                cardAction: .openVibeSelector
            )
        }
    }

    static func modelState(isVibesAIInstalled: Bool) -> ModelState {
        isVibesAIInstalled ? .installed : .missing
    }
}
