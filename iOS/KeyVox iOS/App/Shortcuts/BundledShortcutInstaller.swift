import Foundation
import UIKit

/// Why a signed shortcut bundled with the app could not be handed to the Shortcuts app.
enum BundledShortcutInstallationFailure: Error {
    case missingBundledShortcut
    case unableToOpenShortcut
    case shortcutsAppUnavailable
}

/// Hands a signed shortcut bundled with the app to the Shortcuts app, which asks the person to
/// add it. Each shortcut's own installer names the file and words its failures.
@MainActor
enum BundledShortcutInstaller {
    static func openInstallation(ofShortcutNamed shortcutName: String) async throws {
        guard let shortcutURL = Bundle.main.url(
            forResource: shortcutName,
            withExtension: "shortcut"
        ) else {
            throw BundledShortcutInstallationFailure.missingBundledShortcut
        }

        if #available(iOS 26.0, *) {
            guard await UIApplication.shared.open(shortcutURL) else {
                throw BundledShortcutInstallationFailure.shortcutsAppUnavailable
            }
            return
        }

        guard let presenter = activePresentationViewController else {
            throw BundledShortcutInstallationFailure.unableToOpenShortcut
        }

        let activityViewController = UIActivityViewController(
            activityItems: [shortcutURL],
            applicationActivities: nil
        )
        if let popoverPresentationController = activityViewController.popoverPresentationController {
            popoverPresentationController.sourceView = presenter.view
            popoverPresentationController.sourceRect = CGRect(
                x: presenter.view.bounds.midX,
                y: presenter.view.bounds.midY,
                width: 1,
                height: 1
            )
        }
        presenter.present(activityViewController, animated: true)
    }

    private static var activePresentationViewController: UIViewController? {
        topViewController(from: AppForegroundWindow.current?.rootViewController)
    }

    private static func topViewController(from viewController: UIViewController?) -> UIViewController? {
        if let presentedViewController = viewController?.presentedViewController {
            return topViewController(from: presentedViewController)
        }
        if let navigationController = viewController as? UINavigationController {
            return topViewController(from: navigationController.visibleViewController)
        }
        if let tabBarController = viewController as? UITabBarController {
            return topViewController(from: tabBarController.selectedViewController)
        }
        return viewController
    }
}
