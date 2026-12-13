import UIKit

/// Finds the bar button the system made for one of a page toolbar's leading items, which says
/// where the system drew that item even when the page cannot measure it: the system draws a
/// titled toolbar button itself.
enum PageToolbarBarItem {
    /// The bar button for the page toolbar's leading item at `index`, counting from Reading
    /// Options at 0, found from any view on the page.
    static func leading(at index: Int, from view: UIView) -> UIBarButtonItem? {
        var responder: UIResponder? = view
        while let current = responder {
            if let navigationItem = (current as? UIViewController)?.navigationController?.topViewController?.navigationItem {
                let items = navigationItem.leadingItemGroups.flatMap(\.barButtonItems)
                return items.indices.contains(index) ? items[index] : nil
            }
            responder = current.next
        }
        return nil
    }
}
