import Combine
import Foundation

/// Decides which KeyVox Vibes sheet a tap or link opens, from whether the user has started with Vibes.
@MainActor
final class KeyVoxVibesSheetController: ObservableObject {
    enum SheetPresentation: Equatable {
        case intro(KeyVoxVibesSheetView.IntroPresentation)
        case info(KeyVoxVibesSheetView.IntroPresentation)
    }

    @Published private(set) var sheetPresentation: SheetPresentation?
    @Published private(set) var hasInteractedWithVibes: Bool

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        hasInteractedWithVibes = defaults.bool(forKey: UserDefaultsKeys.App.hasInteractedWithKeyVoxVibes)
    }

    func presentIntroSheet() {
        guard hasInteractedWithVibes == false else {
            dismissSheet()
            return
        }

        sheetPresentation = .intro(.full)
    }

    func presentModelSetupSheet() {
        sheetPresentation = .intro(.modelSetup)
    }

    func presentHelpSheet() {
        sheetPresentation = hasInteractedWithVibes ? .info(.usageOnly) : .intro(.full)
    }

    func dismissSheet() {
        sheetPresentation = nil
    }

    /// Try Now was tapped: the introduction is done with, and Vibes is ready to use.
    func startUsingVibes() {
        markVibesInteracted()
        dismissSheet()
    }

    func markVibesInteracted() {
        defaults.set(true, forKey: UserDefaultsKeys.App.hasInteractedWithKeyVoxVibes)
        guard hasInteractedWithVibes == false else { return }
        hasInteractedWithVibes = true
    }
}
