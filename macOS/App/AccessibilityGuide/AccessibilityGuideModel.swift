import Combine

@MainActor
final class AccessibilityGuideModel: ObservableObject {
    @Published var isKeyVoxRecentlyRequested: Bool

    init(isKeyVoxRecentlyRequested: Bool) {
        self.isKeyVoxRecentlyRequested = isKeyVoxRecentlyRequested
    }
}
