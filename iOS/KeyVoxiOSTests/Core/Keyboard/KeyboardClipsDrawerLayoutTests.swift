import CoreGraphics
import Testing
@testable import KeyVox_iOS

/// A held tile of the Clips drawer grows to two rows down from its place where there is room
/// under it, up from its place where there is not, and always stays inside the part of the list
/// that shows whole.
struct KeyboardClipsDrawerLayoutTests {
    private let layout = KeyboardClipsDrawerLayout(width: 300, tileHeight: 40, spacing: 6, sideRoom: 4)

    /// The part of the list a drawer four rows tall shows whole, scrolled down by `offset`.
    private func range(scrolledBy offset: CGFloat = 0) -> ClosedRange<CGFloat> {
        let height = layout.contentHeight(tileCount: 4)
        return (offset + KeyboardClipsDrawerLayout.edgeInset)...(offset + height - KeyboardClipsDrawerLayout.edgeInset)
    }

    @Test func aGrownTileIsTwoRowsTallAndAsWideAsTheDrawer() {
        let grown = layout.grownFrame(at: 0, within: range())
        #expect(grown.height == layout.frame(at: 1).maxY - layout.frame(at: 0).minY)
        #expect(grown.width == layout.width)
    }

    @Test func aTileGrowsDownWhereThereIsRoomUnderIt() {
        for index in 0...2 {
            let grown = layout.grownFrame(at: index, within: range())
            #expect(grown.minY == layout.frame(at: index).minY)
            #expect(grown.maxY == layout.frame(at: index + 1).maxY)
        }
    }

    @Test func aTileGrowsUpWhereThereIsNoRoomUnderIt() {
        let grown = layout.grownFrame(at: 3, within: range())
        #expect(grown.maxY == layout.frame(at: 3).maxY)
        #expect(grown.minY == layout.frame(at: 2).minY)
    }

    @Test func aTileWithRoomNeitherWayGrowsAboutItsMiddleInsideTheRange() {
        // The range holds two rows and starts and ends halfway through a tile.
        let half = layout.tileHeight / 2
        let narrow = (layout.frame(at: 1).minY - half)...(layout.frame(at: 1).minY - half + layout.grownHeight)
        let grown = layout.grownFrame(at: 1, within: narrow)
        #expect(grown.minY == narrow.lowerBound)
        #expect(grown.maxY == narrow.upperBound)
    }

    @Test func aGrownTileStaysInsideTheRangeWhereverTheListIsScrolled() {
        for offset in stride(from: CGFloat(0), through: layout.step * 2, by: 7) {
            let range = range(scrolledBy: offset)
            for index in 0...5 {
                let grown = layout.grownFrame(at: index, within: range)
                #expect(grown.minY >= range.lowerBound)
                #expect(grown.maxY <= range.upperBound)
            }
        }
    }
}
