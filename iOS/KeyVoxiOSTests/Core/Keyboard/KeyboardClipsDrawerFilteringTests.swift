import Foundation
import KeyVoxClips
import Testing
@testable import KeyVox_iOS

@MainActor
struct KeyboardClipsDrawerFilteringTests {
    typealias Model = KeyboardClipsDrawerTileView.Model
    typealias Content = KeyboardClipsDrawerView.Content

    private func clip(_ color: ClipColor, _ shape: ClipShape) -> Model {
        Model(clipID: UUID(), icon: .clip(ClipLook(shape: shape, color: color)), name: nil, text: "")
    }

    @Test func scratchIsExcludedOnlyWhileFilteringAndOrderIsStable() {
        let first = clip(.red, .heart)
        let last = clip(.red, .circle)
        let scratch = Model(clipID: nil, icon: .asset(""), name: nil, text: "")
        let source = Content(sections: [
            .init(tiles: [first, clip(.blue, .ghost), last], leadsFullWidth: true, isReorderable: true),
            .init(tiles: [scratch], leadsFullWidth: true, isReorderable: false),
        ])
        let result = source.filtered(by: ClipFilter(color: .red))
        #expect(result.sections.map(\.tiles) == [[first, last], []])
        #expect(result.sections.map(\.isReorderable) == source.sections.map(\.isReorderable))
        #expect(result.sections.map(\.leadsFullWidth) == source.sections.map(\.leadsFullWidth))
        #expect(source.filtered(by: ClipFilter()) == source)
        #expect(Content(sections: [source.sections[1]]).filterOptions.isEmpty)
    }

    @Test func matchesInSecondSectionKeepTheirSectionAndTakeTheLeadSlot() {
        let match = clip(.mint, .diamond)
        let source = Content(sections: [
            .init(tiles: [clip(.blue, .diamond)], leadsFullWidth: true, isReorderable: true),
            .init(tiles: [clip(.mint, .ghost), match], leadsFullWidth: false, isReorderable: false),
        ])
        let result = source.filtered(by: ClipFilter(color: .mint, shape: .diamond))
        #expect(result.sections.map(\.tiles) == [[], [match]])
        #expect(result.layoutSections(filtered: true)[1].leadsFullWidth)
        #expect(!source.layoutSections(filtered: false)[1].leadsFullWidth)
        #expect(source.filterOptions.colors(for: ClipFilter(shape: .diamond)) == [.mint, .blue])
    }
}
