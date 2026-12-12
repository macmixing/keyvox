import CoreGraphics
import KeyVoxClips

/// Where a Clips drawer puts its tiles: runs of tiles one under another (`Section`), each in one
/// column or two (`ClipGridSlots`), every tile as tall as a key and as far apart as keys are, with
/// a little room above the first and below the last; and where a held tile grows to when it shows
/// more of its text. The keyboard's drawer and the app's draw their tiles by it alike.
struct KeyboardClipsDrawerLayout: Equatable {
    /// A run of tiles that starts on a row of its own.
    struct Section: Equatable {
        let count: Int
        /// Whether its first tile has a row of its own when there are two columns.
        let leadsFullWidth: Bool
        /// Whether its last tile has a row of its own after the others.
        var trailsFullWidth = false
    }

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
    /// The room between the last row of one run and the first row of the next.
    let sectionSpacing: CGFloat
    /// The room between each side of the drawer and the edge of what holds it, which a lifted tile
    /// may grow into.
    let sideRoom: CGFloat
    /// 1 or 2 (`ClipGridColumns`).
    let columns: Int
    let isRightToLeft: Bool
    var sections: [Section]

    /// How much larger a lifted tile is drawn: as much as a lifted clip in a Clips drawer, or as
    /// much as the room at the drawer's sides lets a tile as wide as the drawer grow and still
    /// show whole.
    var liftScale: CGFloat {
        guard width > 0 else { return 1 }
        return min(ClipRowLook.liftScale, (width + 2 * max(sideRoom, 0)) / width)
    }

    /// How far it is from one row's top to the next one's.
    var step: CGFloat { tileHeight + spacing }

    /// How tall a tile is that spans `rows` rows.
    func height(rows: Int) -> CGFloat { tileHeight + CGFloat(max(rows, 1) - 1) * step }

    /// How wide a tile that shares its row is.
    var halfWidth: CGFloat { max((width - spacing) / 2, 0) }

    func slots(in section: Int) -> ClipGridSlots {
        let section = sections[section]
        return ClipGridSlots(
            columns: columns,
            leadsFullWidth: section.leadsFullWidth,
            trailingIndex: section.trailsFullWidth ? section.count - 1 : nil
        )
    }

    /// The top of `section`'s first row; a run with no tiles takes no room.
    func top(of section: Int) -> CGFloat {
        var top = Self.edgeInset
        for index in 0..<section {
            let rows = slots(in: index).rowCount(for: sections[index].count)
            guard rows > 0 else { continue }
            top += CGFloat(rows) * step - spacing + sectionSpacing
        }
        return top
    }

    /// Where the tile at place `index` of `section` sits.
    func frame(section: Int, index: Int) -> CGRect {
        let slot = slots(in: section).slot(at: index)
        let y = top(of: section) + CGFloat(slot.row) * step
        guard slot.fillsRow == false else {
            return CGRect(x: 0, y: y, width: width, height: tileHeight)
        }
        let leadingX = CGFloat(slot.column) * (halfWidth + spacing)
        let x = isRightToLeft ? width - leadingX - halfWidth : leadingX
        return CGRect(x: x, y: y, width: halfWidth, height: tileHeight)
    }

    /// The line between the run before `section` and `section`, in the middle of the room between
    /// them; nil where either has no tiles.
    func dividerFrame(before section: Int, thickness: CGFloat) -> CGRect? {
        guard section > 0, sections[section].count > 0, sections[..<section].contains(where: { $0.count > 0 }) else {
            return nil
        }
        let below = top(of: section)
        return CGRect(x: 0, y: below - sectionSpacing / 2 - thickness / 2, width: width, height: thickness)
    }

    /// The place in `section` a tile held over `point` would land on: the place whose slot the
    /// point is over, kept inside the run.
    func landingIndex(section: Int, at point: CGPoint) -> Int {
        let row = Int(((point.y - top(of: section)) / step).rounded(.down))
        let leadingX = isRightToLeft ? width - point.x : point.x
        let column = leadingX < width / 2 ? 0 : 1
        return slots(in: section).index(row: row, column: column, count: sections[section].count)
    }

    /// Where a tile resting in `frame` grows to, `rows` rows tall, inside the part of the list that
    /// shows whole (`range`, from its top to its bottom): as wide as the drawer, over its neighbor
    /// in a shared row; down from its place where there is room under it, up from its place where
    /// there is room over it, and otherwise about its middle, moved to stay inside.
    func grownFrame(from frame: CGRect, within range: ClosedRange<CGFloat>, rows: Int) -> CGRect {
        let grownHeight = height(rows: rows)
        // A tile that sits right at an edge of the range still has its room there.
        let slack: CGFloat = 0.5
        let top: CGFloat
        if frame.minY >= range.lowerBound - slack, frame.minY + grownHeight <= range.upperBound + slack {
            top = frame.minY
        } else if frame.maxY <= range.upperBound + slack, frame.maxY - grownHeight >= range.lowerBound - slack {
            top = frame.maxY - grownHeight
        } else {
            top = frame.midY - grownHeight / 2
        }
        let lowestTop = max(range.upperBound - grownHeight, range.lowerBound)
        return CGRect(
            x: 0,
            y: min(max(top, range.lowerBound), lowestTop),
            width: width,
            height: grownHeight
        )
    }

    /// The height of every run with the room above and below them.
    var contentHeight: CGFloat {
        guard let last = sections.indices.last(where: { sections[$0].count > 0 }) else { return 0 }
        let rows = slots(in: last).rowCount(for: sections[last].count)
        return top(of: last) + CGFloat(rows) * step - spacing + Self.edgeInset
    }
}
