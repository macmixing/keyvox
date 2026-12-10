import CoreGraphics
import Testing
@testable import KeyVox_iOS

/// A Clips drawer puts the first starred clip on a row of its own and the rest in pairs, mirrored
/// right to left, starts each run on a new row, and in one column puts every tile on a row of its
/// own; a held tile grows to two rows as wide as the drawer, down from its place where there is
/// room under it, up from its place where there is not, and always inside the part of the list
/// that shows whole.
struct KeyboardClipsDrawerLayoutTests {
    private func layout(
        columns: Int = 2,
        isRightToLeft: Bool = false,
        sections: [KeyboardClipsDrawerLayout.Section] = [.init(count: 5, leadsFullWidth: true), .init(count: 1, leadsFullWidth: true)]
    ) -> KeyboardClipsDrawerLayout {
        KeyboardClipsDrawerLayout(
            width: 300,
            tileHeight: 40,
            spacing: 6,
            sectionSpacing: 6,
            sideRoom: 4,
            columns: columns,
            isRightToLeft: isRightToLeft,
            sections: sections
        )
    }

    /// The part of the list a drawer four rows tall shows whole, scrolled down by `offset`.
    private func range(of layout: KeyboardClipsDrawerLayout, scrolledBy offset: CGFloat = 0) -> ClosedRange<CGFloat> {
        let height = KeyboardClipsDrawerLayout.edgeInset * 2 + 4 * layout.step - layout.spacing
        return (offset + KeyboardClipsDrawerLayout.edgeInset)...(offset + height - KeyboardClipsDrawerLayout.edgeInset)
    }

    @Test func theFirstStarredClipFillsItsRowAndTheRestPairUp() {
        let layout = layout()
        #expect(layout.frame(section: 0, index: 0).width == layout.width)
        let left = layout.frame(section: 0, index: 1)
        let right = layout.frame(section: 0, index: 2)
        #expect(left.width == layout.halfWidth)
        #expect(left.minY == right.minY)
        #expect(left.minX == 0)
        #expect(right.maxX == layout.width)
        #expect(right.minX - left.maxX == layout.spacing)
        #expect(layout.frame(section: 0, index: 3).minY == left.minY + layout.step)
    }

    @Test func rightToLeftPutsTheFirstOfAPairOnTheRight() {
        let layout = layout(isRightToLeft: true)
        #expect(layout.frame(section: 0, index: 1).maxX == layout.width)
        #expect(layout.frame(section: 0, index: 2).minX == 0)
    }

    @Test func aRunStartsOnTheRowAfterAnUnfinishedPair() {
        let layout = layout()
        // Five starred clips take three rows; the last pair has one clip.
        let scratch = layout.frame(section: 1, index: 0)
        #expect(scratch.width == layout.width)
        #expect(scratch.minY == layout.frame(section: 0, index: 4).minY + layout.step)
        #expect(layout.contentHeight == scratch.maxY + KeyboardClipsDrawerLayout.edgeInset)
    }

    @Test func oneColumnPutsEveryTileOnARowOfItsOwn() {
        let layout = layout(columns: 1)
        for index in 0..<5 {
            let frame = layout.frame(section: 0, index: index)
            #expect(frame.width == layout.width)
            #expect(frame.minY == KeyboardClipsDrawerLayout.edgeInset + CGFloat(index) * layout.step)
        }
    }

    @Test func aHeldTileLandsOnTheSlotUnderIt() {
        let layout = layout()
        for index in 0..<5 {
            let frame = layout.frame(section: 0, index: index)
            #expect(layout.landingIndex(section: 0, at: CGPoint(x: frame.midX, y: frame.midY)) == index)
        }
        // The empty half of the last row lands on the last clip.
        let last = layout.frame(section: 0, index: 4)
        #expect(layout.landingIndex(section: 0, at: CGPoint(x: layout.width - 1, y: last.midY)) == 4)
    }

    @Test func aGrownTileIsTwoRowsTallAndAsWideAsTheDrawer() {
        let layout = layout()
        for index in 0..<3 {
            let grown = layout.grownFrame(from: layout.frame(section: 0, index: index), within: range(of: layout), rows: 2)
            #expect(grown.height == layout.height(rows: 2))
            #expect(grown.minX == 0)
            #expect(grown.width == layout.width)
        }
    }

    @Test func aTileGrownToOneRowKeepsItsOwnRow() {
        let layout = layout()
        for index in 0..<5 {
            let frame = layout.frame(section: 0, index: index)
            let grown = layout.grownFrame(from: frame, within: range(of: layout), rows: 1)
            #expect(grown.minY == frame.minY)
            #expect(grown.height == frame.height)
            #expect(grown.width == layout.width)
        }
    }

    @Test func aTileGrowsDownWhereThereIsRoomUnderIt() {
        let layout = layout(columns: 1)
        for index in 0...2 {
            let frame = layout.frame(section: 0, index: index)
            let grown = layout.grownFrame(from: frame, within: range(of: layout), rows: 2)
            #expect(grown.minY == frame.minY)
            #expect(grown.maxY == layout.frame(section: 0, index: index + 1).maxY)
        }
    }

    @Test func aTileGrowsUpWhereThereIsNoRoomUnderIt() {
        let layout = layout(columns: 1)
        let grown = layout.grownFrame(from: layout.frame(section: 0, index: 3), within: range(of: layout), rows: 2)
        #expect(grown.maxY == layout.frame(section: 0, index: 3).maxY)
        #expect(grown.minY == layout.frame(section: 0, index: 2).minY)
    }

    @Test func aTileWithRoomNeitherWayGrowsAboutItsMiddleInsideTheRange() {
        let layout = layout(columns: 1)
        // The range holds two rows and starts and ends halfway through a tile.
        let half = layout.tileHeight / 2
        let top = layout.frame(section: 0, index: 1).minY - half
        let narrow = top...(top + layout.height(rows: 2))
        let grown = layout.grownFrame(from: layout.frame(section: 0, index: 1), within: narrow, rows: 2)
        #expect(grown.minY == narrow.lowerBound)
        #expect(grown.maxY == narrow.upperBound)
    }

    @Test func aGrownTileStaysInsideTheRangeWhereverTheListIsScrolled() {
        let layout = layout()
        for offset in stride(from: CGFloat(0), through: layout.step * 2, by: 7) {
            let range = range(of: layout, scrolledBy: offset)
            for index in 0..<5 {
                let grown = layout.grownFrame(from: layout.frame(section: 0, index: index), within: range, rows: 2)
                #expect(grown.minY >= range.lowerBound)
                #expect(grown.maxY <= range.upperBound)
            }
        }
    }
}
