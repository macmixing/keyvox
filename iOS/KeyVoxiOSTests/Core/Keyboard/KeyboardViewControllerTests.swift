import UIKit
import Testing
@testable import KeyVox_iOS

@MainActor
struct KeyboardViewControllerTests {
    @Test func disappearanceLeavesTheConstrainedViewsMountedAndStopsIPC() throws {
        let controller = KeyboardViewController(nibName: nil, bundle: nil)
        controller.loadViewIfNeeded()
        controller.viewWillAppear(false)
        let root = try #require(controller.rootContainerView)
        let overlay = try #require(controller.popupOverlayView)

        #expect(controller.debugIPCObserverRegistrationActive)

        controller.viewWillDisappear(false)
        controller.viewDidDisappear(false)

        #expect(root.superview === controller.view)
        #expect(overlay.superview === controller.view)
        #expect(root.isHidden)
        #expect(overlay.isHidden)
        #expect(controller.debugIPCObserverRegistrationActive == false)
        #expect(controller.debugHasHostLifecycleObservers)
    }

    @Test func reappearingShowsAndRebindsTheSameViews() throws {
        let controller = KeyboardViewController(nibName: nil, bundle: nil)
        controller.loadViewIfNeeded()
        controller.viewWillAppear(false)
        let root = try #require(controller.rootContainerView)

        controller.viewWillDisappear(false)
        controller.viewDidDisappear(false)
        controller.viewWillAppear(false)

        #expect(controller.rootContainerView === root)
        #expect(root.isHidden == false)
        #expect(controller.debugIPCObserverRegistrationActive)
    }

    @Test func fullAccessInstructionsCloseAcrossPresentations() throws {
        let controller = KeyboardViewController(nibName: nil, bundle: nil)
        controller.loadViewIfNeeded()
        controller.viewWillAppear(false)
        controller.setFullAccessInstructionsPresented(true)
        let instructions = try #require(controller.fullAccessView)

        #expect(instructions.isHidden == false)

        controller.viewWillDisappear(false)
        controller.viewDidDisappear(false)
        controller.viewWillAppear(false)

        #expect(instructions.superview === controller.view)
        #expect(instructions.isHidden)
        #expect(controller.rootContainerView?.isHidden == false)
    }

    @Test func hostBackgroundingKeepsThePresentationBound() throws {
        let controller = KeyboardViewController(nibName: nil, bundle: nil)
        controller.loadViewIfNeeded()
        controller.viewWillAppear(false)
        let root = try #require(controller.rootContainerView)

        NotificationCenter.default.post(name: NSNotification.Name.NSExtensionHostWillResignActive, object: nil)
        controller.viewWillDisappear(false)
        controller.viewDidDisappear(false)
        NotificationCenter.default.post(name: NSNotification.Name.NSExtensionHostDidBecomeActive, object: nil)

        #expect(controller.rootContainerView === root)
        #expect(root.isHidden == false)
        #expect(controller.debugIPCObserverRegistrationActive)
        #expect(controller.debugHasHostLifecycleObservers)
    }

    @Test func deallocationLeavesRemovalToTheHostViewOwner() throws {
        weak var releasedController: KeyboardViewController?
        let (hostView, root) = try autoreleasepool {
            let controller = KeyboardViewController(nibName: nil, bundle: nil)
            controller.loadViewIfNeeded()
            controller.viewWillAppear(false)
            releasedController = controller
            let hostView = try #require(controller.view)
            let root = try #require(controller.rootContainerView)
            // Model UIKit retaining the old input view after disconnecting the controller.
            controller.view = UIView()
            return (hostView, root)
        }

        #expect(releasedController == nil)
        #expect(root.superview === hostView)
    }

    @Test func theNextKeyboardOnScreenReleasesTheOneItsAppLeftBehind() throws {
        let leftBehind = KeyboardViewController(nibName: nil, bundle: nil)
        weak var root: UIView?
        weak var overlay: UIView?
        autoreleasepool {
            appear(leftBehind)
            root = leftBehind.rootContainerView
            overlay = leftBehind.popupOverlayView
            NotificationCenter.default.post(name: NSNotification.Name.NSExtensionHostWillResignActive, object: nil)
            leftBehind.viewWillDisappear(false)
            leftBehind.viewDidDisappear(false)
        }
        #expect(root != nil)
        #expect(overlay != nil)

        let next = KeyboardViewController(nibName: nil, bundle: nil)
        autoreleasepool { appear(next) }

        #expect(leftBehind.rootContainerView == nil)
        #expect(leftBehind.popupOverlayView == nil)
        #expect(root == nil)
        #expect(overlay == nil)
        #expect(leftBehind.debugIPCObserverRegistrationActive == false)
        #expect(next.rootContainerView?.isHidden == false)
        #expect(next.debugIPCObserverRegistrationActive)
    }

    @Test func aKeyboardThatLeavesAfterTheNextOneAppearedIsReleased() async {
        let leaving = KeyboardViewController(nibName: nil, bundle: nil)
        let next = KeyboardViewController(nibName: nil, bundle: nil)
        appear(leaving)
        appear(next)

        leaving.viewWillDisappear(false)
        leaving.viewDidDisappear(false)
        #expect(leaving.rootContainerView != nil)
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        #expect(leaving.rootContainerView == nil)
        #expect(next.rootContainerView?.isHidden == false)
        #expect(next.debugIPCObserverRegistrationActive)
    }

    @Test func releasingAKeyboardKeepsTheDictationTheNextOneOffers() {
        let store = KeyboardRescuedDictationStore()
        let previous = store.dictation
        defer {
            store.clear()
            if let previous { store.save(previous) }
        }
        let leftBehind = KeyboardViewController(nibName: nil, bundle: nil)
        appear(leftBehind)
        let dictation = KeyboardRescuedDictationStore.Dictation(text: "kept", artifactID: nil, styleIdentifier: nil)
        store.save(dictation)
        leftBehind.hasShownRescuedDictation = true
        NotificationCenter.default.post(name: NSNotification.Name.NSExtensionHostWillResignActive, object: nil)
        leftBehind.viewWillDisappear(false)
        leftBehind.viewDidDisappear(false)

        let next = KeyboardViewController(nibName: nil, bundle: nil)
        appear(next)

        #expect(leftBehind.rootContainerView == nil)
        #expect(store.dictation == dictation)
        #expect(next.isShowingRescuedDictation)
    }

    @Test func aReleasedKeyboardShownAgainIsSetUpAnew() throws {
        let leftBehind = KeyboardViewController(nibName: nil, bundle: nil)
        appear(leftBehind)
        leftBehind.viewWillDisappear(false)
        leftBehind.viewDidDisappear(false)
        appear(KeyboardViewController(nibName: nil, bundle: nil))
        #expect(leftBehind.rootContainerView == nil)

        appear(leftBehind)

        let root = try #require(leftBehind.rootContainerView)
        #expect(root.superview === leftBehind.view)
        #expect(root.isHidden == false)
        #expect(leftBehind.debugIPCObserverRegistrationActive)
    }

    @Test func keyboardsOnScreenTogetherKeepTheirViews() throws {
        let first = KeyboardViewController(nibName: nil, bundle: nil)
        let second = KeyboardViewController(nibName: nil, bundle: nil)
        appear(first)
        let root = try #require(first.rootContainerView)

        appear(second)

        #expect(first.rootContainerView === root)
        #expect(first.debugIPCObserverRegistrationActive)
        #expect(second.debugIPCObserverRegistrationActive)
    }

    @Test func anotherAppsActivityLeavesAKeyboardAsItIs() {
        let anotherApp = NSObject()
        let keyboard = KeyboardViewController(nibName: nil, bundle: nil)
        appear(keyboard)

        NotificationCenter.default.post(name: NSNotification.Name.NSExtensionHostWillResignActive, object: anotherApp)
        #expect(keyboard.extensionHostIsActive)

        keyboard.viewWillDisappear(false)
        keyboard.viewDidDisappear(false)
        NotificationCenter.default.post(name: NSNotification.Name.NSExtensionHostDidBecomeActive, object: anotherApp)

        #expect(keyboard.debugIPCObserverRegistrationActive == false)
        #expect(keyboard.rootContainerView?.isHidden == true)
    }

    private func appear(_ keyboard: KeyboardViewController) {
        keyboard.loadViewIfNeeded()
        keyboard.viewWillAppear(false)
        keyboard.viewDidAppear(false)
    }
}
