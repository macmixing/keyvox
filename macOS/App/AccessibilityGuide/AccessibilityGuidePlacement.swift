import CoreGraphics

/// Decides where the Accessibility guide sits next to the System Settings window.
enum AccessibilityGuidePlacement {
    static let gap: CGFloat = 12

    static func origin(panelSize: CGSize, settingsFrame: CGRect, visibleFrame: CGRect) -> CGPoint {
        let roomOnRight = visibleFrame.maxX - settingsFrame.maxX
        let roomOnLeft = settingsFrame.minX - visibleFrame.minX
        let neededRoom = panelSize.width + gap

        let x = roomOnRight >= neededRoom || roomOnRight >= roomOnLeft
            ? settingsFrame.maxX + gap
            : settingsFrame.minX - neededRoom
        let y = settingsFrame.maxY - panelSize.height

        return CGPoint(
            x: max(visibleFrame.minX, min(x, visibleFrame.maxX - panelSize.width)),
            y: max(visibleFrame.minY, min(y, visibleFrame.maxY - panelSize.height))
        )
    }
}
