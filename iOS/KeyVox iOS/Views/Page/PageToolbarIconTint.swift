import SwiftUI
import UIKit

/// The tint a titled page toolbar button is drawn in. The system draws the button's icon in its
/// tint both in the toolbar and in the toolbar's More menu, which it lays on the window outside
/// the page. The tint is the page's color in the toolbar, which `PageToolbarIconTintMarker`
/// marks, and the menu's text color everywhere else, so in the More menu the icon matches its
/// title.
enum PageToolbarIconTint {
    /// Whether a view is in a page's toolbar rather than in a menu the system lays over the page.
    struct ToolbarTrait: UITraitDefinition {
        static let defaultValue = false
    }

    /// The color a turned-off button's icon is drawn in: the page's color, faded, in the toolbar,
    /// and the menu's color for a turned-off item everywhere else.
    static func disabledColor(pageColor: Color) -> UIColor {
        let pageColor = UIColor(pageColor)
        return UIColor { traits in
            traits[ToolbarTrait.self] ? pageColor : UIColor.tertiaryLabel.resolvedColor(with: traits)
        }
    }

    static func tint(pageColor: Color) -> Color {
        let pageColor = UIColor(pageColor)
        return Color(uiColor: UIColor { traits in
            traits[ToolbarTrait.self] ? pageColor : UIColor.label.resolvedColor(with: traits)
        })
    }
}
