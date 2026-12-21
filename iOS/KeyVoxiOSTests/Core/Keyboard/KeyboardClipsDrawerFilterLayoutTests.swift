import CoreGraphics
import Testing
@testable import KeyVox_iOS

struct KeyboardClipsDrawerFilterLayoutTests {
    private func layout(open: Bool = true, height: CGFloat = 240, scale: CGFloat = 1) -> KeyboardClipsDrawerFilterLayout {
        .init(bounds: CGRect(x: 0, y: 0, width: 320, height: height), tileHeight: 40, spacing: 6, scale: scale, isOpen: open)
    }

    @Test func pullMustShowTheWholeRowAtRelease() {
        let bar = layout(open: false)
        #expect(!bar.reveals(onReleaseAt: 0))
        #expect(!bar.reveals(onReleaseAt: -bar.height + 1))
        #expect(bar.reveals(onReleaseAt: -bar.height))
        #expect(bar.reveals(onReleaseAt: -bar.height - 1))
        #expect(!layout(open: false, height: 60).reveals(onReleaseAt: -100))
    }

    @Test func rowTracksThePullAndRetreatsWithTheList() {
        let bar = layout(open: false)
        let half = bar.height / 2
        for pull in [0, half, bar.height, bar.height * 3, half, 0] {
            let top = bar.rowOrigin(duringPullAt: -pull) + pull
            #expect(top == min(pull - bar.height, 0))
            #expect(bar.viewport == bar.bounds)
        }
    }

    @Test func pinningPreservesTheRowAndFirstTilePositions() {
        for height: CGFloat in [240, 106] {
            let bar = layout(open: false, height: height)
            let pinned = layout(height: height)
            for pull in [bar.height, bar.height * 3] {
                #expect(bar.rowOrigin(duringPullAt: -pull) + pull == 0)
                #expect(pinned.viewport.minY - bar.offsetAfterPinning(from: -pull) == pull)
            }
        }
    }

    @Test func onlyTheListShrinksAndItsBottomStaysPinned() {
        let full = layout(open: false)
        #expect(full.viewport == full.bounds)
        let bar = layout()
        #expect(bar.viewport.minY == 32)
        #expect(bar.viewport.maxY == full.bounds.maxY)
        #expect(bar.viewport.width == full.bounds.width)
        #expect(layout(scale: 0.75).height == 24)
        let compact = layout(height: 106)
        #expect(compact.height == 16)
        #expect(compact.viewport.height - 2 * compact.fadeLength >= 2 * compact.tileHeight + compact.spacing)
        #expect(layout(height: 60).height == 0)
    }

    @Test func controlsFollowMicrophoneAndOptionsStartAtTheToggle() {
        let size = CGSize(width: 400, height: 32)
        typealias Row = KeyboardClipsDrawerFilterLayout.Row
        for hasScratch in [false, true] {
            let left = Row(size: size, scale: 1, count: 3, controlsOnRight: false, hasScratch: hasScratch)
            let right = Row(size: size, scale: 1, count: 3, controlsOnRight: true, hasScratch: hasScratch)
            #expect(left.close.minX == 0)
            #expect(right.close.maxX == size.width)
            if hasScratch {
                #expect(left.close.maxX == left.scratch?.minX)
                #expect(right.close.minX == right.scratch?.maxX)
                #expect(left.scratch?.maxX == left.toggle.minX)
                #expect(right.scratch?.minX == right.toggle.maxX)
            } else {
                #expect(left.scratch == nil && right.scratch == nil)
                #expect(left.close.maxX == left.toggle.minX)
                #expect(right.close.minX == right.toggle.maxX)
            }
            #expect(left.options.minX + left.option(at: 0).minX == left.toggle.maxX)
            #expect(right.options.minX + right.option(at: 0).maxX == right.toggle.minX)
            #expect(left.option(at: 1).midX - left.option(at: 0).midX == 36)
            #expect(right.option(at: 0).midX - right.option(at: 1).midX == 36)
            #expect(left.initialOffset == 0 && right.initialOffset == 0)
        }
    }

    @Test func overflowStartsByControlsAndLeavesAPartialCell() {
        for right in [true, false] {
            for hasScratch in [false, true] {
                let row = KeyboardClipsDrawerFilterLayout.Row(
                    size: CGSize(width: 320, height: 32), scale: 1, count: 12, controlsOnRight: right,
                    hasScratch: hasScratch
                )
                #expect(row.optionsWidth == (hasScratch ? 188 : 232))
                #expect(abs(row.optionsWidth / row.cell - (hasScratch ? 4.75 : 5.75)) < 0.001)
                #expect(row.fade == 18)
                #expect(row.initialOffset == (right ? row.contentWidth - row.optionsWidth : 0))
                let last = row.option(at: row.count - 1)
                #expect(abs(right ? last.minX : last.maxX - row.contentWidth) < 0.001)
            }
        }
    }

    @Test func aPickBeyondTheEdgeStartsInsideTheFades() {
        for right in [true, false] {
            for hasScratch in [false, true] {
                let row = KeyboardClipsDrawerFilterLayout.Row(
                    size: CGSize(width: 320, height: 32), scale: 1, count: 12, controlsOnRight: right,
                    hasScratch: hasScratch
                )
                #expect(row.offset(showing: nil) == row.initialOffset)
                #expect(row.offset(showing: 0) == row.initialOffset)
                for index in [7, row.count - 1] {
                    let offset = row.offset(showing: index)
                    let frame = row.option(at: index)
                    #expect(offset >= 0 && offset <= row.contentWidth - row.optionsWidth)
                    let start = offset == 0 ? 0 : offset + row.fade
                    let end = offset == row.contentWidth - row.optionsWidth
                        ? row.contentWidth : offset + row.optionsWidth - row.fade
                    #expect(frame.minX >= start - 0.001 && frame.maxX <= end + 0.001)
                }
            }
        }
    }
}
