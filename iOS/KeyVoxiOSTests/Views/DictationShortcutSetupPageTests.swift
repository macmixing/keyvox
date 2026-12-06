import Testing
@testable import KeyVox_iOS

struct DictationShortcutSetupPageTests {
    private static let hingeHasActionButton = AppActionButtonPresence.hasActionButton(isPad: false, hasHinge: true)

    @Test func aDeviceWithAnActionButtonShowsEveryPage() {
        #expect(DictationShortcutSetupPage.available(hasActionButton: true) == DictationShortcutSetupPage.allCases)
        #expect(DictationShortcutSetupPage.finalPage(hasActionButton: true) == .actionButtonDemoHandoff)
    }

    @Test func aHingeDeviceSkipsTheActionButtonPagesAndEndsOnAddShortcut() {
        let pages = DictationShortcutSetupPage.available(hasActionButton: Self.hingeHasActionButton)

        #expect(pages == [.shortcutIntro, .addShortcut])
        #expect(DictationShortcutSetupPage.finalPage(hasActionButton: Self.hingeHasActionButton) == .addShortcut)
        #expect(DictationShortcutSetupPage.addShortcut.next(hasActionButton: Self.hingeHasActionButton) == nil)
        #expect(DictationShortcutSetupPage.addShortcut.previous(hasActionButton: Self.hingeHasActionButton) == .shortcutIntro)
        #expect(DictationShortcutSetupPage.addShortcut.availableIndex(hasActionButton: Self.hingeHasActionButton) == 1)
    }

    @Test func aGuideOnAnActionButtonPageLandsOnTheLastPageWhenThePageIsHidden() {
        for page in DictationShortcutSetupPage.allCases where page.isActionButtonPage {
            #expect(page.shownPage(hasActionButton: Self.hingeHasActionButton) == .addShortcut)
            #expect(page.shownPage(hasActionButton: true) == page)
        }
        for page in DictationShortcutSetupPage.allCases where page.isActionButtonPage == false {
            #expect(page.shownPage(hasActionButton: Self.hingeHasActionButton) == page)
        }
    }
}
