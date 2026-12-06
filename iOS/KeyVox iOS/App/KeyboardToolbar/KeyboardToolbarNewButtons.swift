import Foundation

/// Which keyboard toolbar buttons the KeyVox app marks New. The update that adds a button lists it
/// in `addedInThisUpdate`, and that is all its New markers need. A listed button is new on this
/// device from that update until the end of the next visit to the Toolbar screen, and only while it
/// is off the toolbar. Which buttons have been shown as new is saved in this device's App Group
/// defaults, as their raw values separated by spaces, and never synced.
nonisolated enum KeyboardToolbarNewButtons {
    /// The buttons the current update adds. They arrive off the toolbar: an update never changes
    /// anyone's layout.
    static let addedInThisUpdate: Set<KeyboardToolbarButton> = [
        .autoCapitalization,
        .autoCorrection,
    ]

    /// The buttons of `added` that are new: not yet shown on this device, per `shownRawValue`, and
    /// not on `layout`.
    static func newButtons(
        added: Set<KeyboardToolbarButton>,
        shownRawValue: String?,
        layout: KeyboardToolbarLayout
    ) -> Set<KeyboardToolbarButton> {
        let shown = rawValues(in: shownRawValue)
        return added.filter { shown.contains($0.rawValue) == false && layout.contains($0) == false }
    }

    /// `shownRawValue` with every button of `added` saved as shown. Raw values this version does not
    /// know, saved by another version, are kept.
    static func rawValue(showing added: Set<KeyboardToolbarButton>, in shownRawValue: String?) -> String {
        rawValues(in: shownRawValue)
            .union(added.map(\.rawValue))
            .sorted()
            .joined(separator: " ")
    }

    private static func rawValues(in rawValue: String?) -> Set<String> {
        Set((rawValue ?? "").split(separator: " ").map(String.init))
    }
}
