import CoreGraphics

/// Where the keyboard's Clips drawer puts its tiles: one column that fills the drawer's width,
/// each tile as tall as a key, as far apart as keys are, with a little room above the first and
/// below the last.
struct KeyboardClipsDrawerLayout: Equatable {
    /// The room above the first tile and below the last.
    static let edgeInset: CGFloat = 2
    /// How far from an edge the list fades out where more of it continues past that edge.
    static let fadeLength: CGFloat = 28
    /// How long that fade takes to come in as the list scrolls away from an edge, and to go as
    /// the list reaches it.
    static let fadeDuration: CFTimeInterval = 0.15

    let width: CGFloat
    let tileHeight: CGFloat
    let spacing: CGFloat
    /// The room between each side of the drawer and the keyboard's edge, which a lifted tile may
    /// grow into.
    let sideRoom: CGFloat

    /// How much larger a lifted tile is drawn: as much as a lifted clip in the app's Clips drawer,
    /// or as much as the room at the drawer's sides lets it grow and still show whole.
    var liftScale: CGFloat {
        guard width > 0 else { return 1 }
        return min(ClipRowLook.liftScale, (width + 2 * max(sideRoom, 0)) / width)
    }

    /// How far it is from one tile's top to the next one's.
    var step: CGFloat { tileHeight + spacing }

    func frame(at index: Int) -> CGRect {
        CGRect(x: 0, y: Self.edgeInset + CGFloat(index) * step, width: width, height: tileHeight)
    }

    /// The height of `tileCount` tiles with the room above and below them.
    func contentHeight(tileCount: Int) -> CGFloat {
        guard tileCount > 0 else { return 0 }
        return frame(at: tileCount - 1).maxY + Self.edgeInset
    }
}
