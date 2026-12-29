import KeyVoxStyleRewrite
import Testing
@testable import KeyVox_iOS

@MainActor
struct KeyVoxVibesAccessMatrixTests {
    @Test func missingModelOpensTheWholeIntroBeforeVibesIsStarted() {
        let matrix = resolve(modelState: .missing, hasInteractedWithVibes: false, selectedVibe: .polished)

        #expect(matrix.mainCardContent == .downloadRequired)
        #expect(matrix.cardControl == .tryNow)
        #expect(matrix.cardAction == .openIntroFlow)
        #expect(matrix.showsVibeSelector == false)
        #expect(matrix.displayedSelectedVibe == .none)
    }

    @Test func missingModelOpensTheDownloadOnceVibesIsStarted() {
        let matrix = resolve(modelState: .missing, hasInteractedWithVibes: true, selectedVibe: .polished)

        #expect(matrix.mainCardContent == .downloadRequired)
        #expect(matrix.cardControl == .download)
        #expect(matrix.cardAction == .openModelSetup)
        #expect(matrix.showsVibeSelector == false)
        #expect(matrix.displayedSelectedVibe == .none)
    }

    @Test(arguments: [true, false])
    func installedModelAlwaysShowsTheVibeSelector(hasInteractedWithVibes: Bool) {
        let matrix = resolve(
            modelState: .installed,
            hasInteractedWithVibes: hasInteractedWithVibes,
            selectedVibe: .polished
        )

        #expect(matrix.mainCardContent == .selectedVibe(.polished))
        #expect(matrix.cardAction == .openVibeSelector)
        #expect(matrix.showsVibeSelector)
        #expect(matrix.displayedSelectedVibe == .polished)
    }

    private func resolve(
        modelState: KeyVoxVibesAccessMatrix.ModelState,
        hasInteractedWithVibes: Bool,
        selectedVibe: StyleRewriteStyle
    ) -> KeyVoxVibesAccessMatrix {
        KeyVoxVibesAccessMatrix.resolve(
            modelState: modelState,
            hasInteractedWithVibes: hasInteractedWithVibes,
            selectedVibe: selectedVibe
        )
    }
}
