import CoreGraphics
import UIKit
import KeyVoxPredictiveKeyboard
import Testing
@testable import KeyVox_iOS

/// The split keyboard puts every key where the system's split keyboard has it on an open iPhone
/// Duo (`KeyboardSplitMeasuredFrames`), scaled to the keyboard's own key grid and gap, shows twice
/// the keys the system shows twice, and, joined, lays a page that may split out exactly as a page
/// that never splits.
struct KeyboardSplitGeometryTests {
    /// Grid widths the split is checked at: the open iPhone Duo's and another, since the split
    /// scales with the grid.
    private let gridWidths: [CGFloat] = [793, 640]

    /// `spans`' keys and second copies as the system would measure them, left to right: in its
    /// points, from the screen's edge, with its gap between keys.
    private func measuredAsSystem(_ spans: KeyboardKeyRowSpans, gridWidth: CGFloat) -> [KeyboardSplitMeasuredFrames.Key] {
        let scale = KeyboardSplitGeometry.scale(gridWidth: gridWidth)
        return (spans.keys + spans.duplicates.map(\.span))
            .sorted { $0.x < $1.x }
            .map { span in
                (
                    x: KeyboardSplitMeasuredFrames.keysMinX + (span.x / scale),
                    width: ((span.width + KeyboardStyle.keySpacing) / scale) - KeyboardSplitMeasuredFrames.keyGap
                )
            }
    }

    private func expectMatch(
        _ spans: KeyboardKeyRowSpans?,
        _ measured: [KeyboardSplitMeasuredFrames.Key],
        gridWidth: CGFloat,
        _ comment: Comment
    ) throws {
        let drawn = measuredAsSystem(try #require(spans, comment), gridWidth: gridWidth)
        try #require(drawn.count == measured.count, comment)
        for (key, apple) in zip(drawn, measured) {
            #expect(abs(key.x - apple.x) <= KeyboardSplitMeasuredFrames.tolerance, comment)
            #expect(abs(key.width - apple.width) <= KeyboardSplitMeasuredFrames.tolerance, comment)
        }
    }

    @Test func everyMeasuredLetterLayoutSplitsWhereTheSystemSplitsIt() throws {
        for (identifier, measuredRows) in KeyboardSplitMeasuredFrames.letterRows {
            let letterRows = KeyboardLetterRows(layout: try LetterKeyLayout.bundled(identifier: identifier))
            try #require(letterRows.rows.count == measuredRows.count, "\(identifier)")
            for gridWidth in gridWidths {
                for (index, row) in letterRows.rows.enumerated() {
                    let plan = KeyboardSplitRowPlan.letters(row, layoutWidth: letterRows.width)
                    try expectMatch(
                        plan.spans(isSplit: true, gridWidth: gridWidth, isLandscape: true),
                        measuredRows[index],
                        gridWidth: gridWidth,
                        "\(identifier) row \(index) at \(gridWidth)"
                    )
                }
            }
        }
    }

    @Test func theNumberAndSymbolPagesSplitWhereTheSystemSplitsThem() throws {
        for page in [KeyboardSymbolPage.primary, .alternate] {
            let rows = KeyboardSymbolLayout.rows(for: page)
            for gridWidth in gridWidths {
                for (index, measured) in KeyboardSplitMeasuredFrames.numberRows.enumerated() {
                    let plan = KeyboardSplitRowPlan.resolve(
                        keys: rows[index],
                        rowIndex: index,
                        rowCount: rows.count,
                        symbolPage: page,
                        keysMode: .full,
                        bottomRow: .standard,
                        letterRows: .current
                    )
                    try expectMatch(
                        plan.spans(isSplit: true, gridWidth: gridWidth, isLandscape: true),
                        measured,
                        gridWidth: gridWidth,
                        "\(page) row \(index) at \(gridWidth)"
                    )
                }
            }
        }
    }

    /// The system's row without its dictation key, as the keyboard draws it: the right half's keys
    /// after the space bar move up to the return key's side, and the space bar takes the room.
    private func withoutDictationKey(
        _ row: [KeyboardSplitMeasuredFrames.Key],
        at dictationKeyIndex: Int?,
        firstRightKeyIndex: Int
    ) -> [KeyboardSplitMeasuredFrames.Key] {
        guard let dictationKeyIndex else { return row }
        var row = row
        row.remove(at: dictationKeyIndex)
        var maxX = KeyboardSplitMeasuredFrames.keysMaxX
        for index in row.indices.reversed() where index > firstRightKeyIndex {
            row[index].x = maxX - row[index].width
            maxX = row[index].x - KeyboardSplitMeasuredFrames.keyGap
        }
        row[firstRightKeyIndex].width = maxX - row[firstRightKeyIndex].x
        return row
    }

    @Test func theBottomRowSplitsWhereTheSystemSplitsItForEveryKindOfField() throws {
        // The system's row starts with the page key, the globe, and the emoji key.
        let leadingKeyCount = 3
        for (keys, measured, dictationKeyIndex) in KeyboardSplitMeasuredFrames.bottomRows {
            let expected = withoutDictationKey(measured, at: dictationKeyIndex, firstRightKeyIndex: leadingKeyCount + 1)
            for gridWidth in gridWidths {
                let plan = KeyboardSplitRowPlan.bottom(leadingKeyCount: leadingKeyCount, keys: keys)
                try expectMatch(
                    plan.spans(isSplit: true, gridWidth: gridWidth, isLandscape: true),
                    expected,
                    gridWidth: gridWidth,
                    "\(keys) at \(gridWidth)"
                )
            }
        }
    }

    @Test func aBottomRowWithoutTheGlobeGivesItsPlaceToTheLeftHalfsLastKey() throws {
        for (keys, measured, _) in KeyboardSplitMeasuredFrames.bottomRows {
            let gridWidth = gridWidths[0]
            let withGlobe = try #require(KeyboardSplitRowPlan.bottom(leadingKeyCount: 3, keys: keys)
                .spans(isSplit: true, gridWidth: gridWidth, isLandscape: true), "\(keys)")
            let withoutGlobe = try #require(KeyboardSplitRowPlan.bottom(leadingKeyCount: 2, keys: keys)
                .spans(isSplit: true, gridWidth: gridWidth, isLandscape: true), "\(keys)")
            _ = measured
            // The page key stays, the emoji key moves into the globe's place, and the key after
            // it starts there and still ends where the left half ends.
            #expect(withoutGlobe.keys[0] == withGlobe.keys[0], "\(keys)")
            #expect(abs(withoutGlobe.keys[1].x - withGlobe.keys[1].x) < 0.001, "\(keys)")
            #expect(abs(withoutGlobe.keys[2].x - withGlobe.keys[2].x) < 0.001, "\(keys)")
            #expect(abs(withoutGlobe.keys[2].maxX - withGlobe.keys[3].maxX) < 0.001, "\(keys)")
            // The right half is the same with or without the globe.
            #expect(Array(withoutGlobe.keys.dropFirst(3)).map(\.x) == Array(withGlobe.keys.dropFirst(4)).map(\.x), "\(keys)")
            #expect(withoutGlobe.duplicates.map(\.span) == withGlobe.duplicates.map(\.span), "\(keys)")
        }
    }

    @Test func theToolbarsSlotsFollowATenKeyRowsHalves() throws {
        let measured = KeyboardSplitMeasuredFrames.numberRows[0]
        for gridWidth in gridWidths {
            // Ten equal slots across the grid, the usual gap apart but for the middle gap.
            let spacing = KeyboardStyle.keySpacing
            let middleGap = KeyboardSplitGeometry.toolbarMiddleGap(gridWidth: gridWidth)
            let slotWidth = (gridWidth - (spacing * 8) - middleGap) / 10
            var x: CGFloat = 0
            let slots = (0..<10).map { index -> KeyboardKeySpan in
                defer { x += slotWidth + (index == 4 ? middleGap : spacing) }
                return KeyboardKeySpan(x: x, width: slotWidth)
            }
            try expectMatch(
                KeyboardKeyRowSpans(keys: slots, duplicates: []),
                measured,
                gridWidth: gridWidth,
                "slots at \(gridWidth)"
            )
        }
    }

    @Test func theNumberPadIsAsWideAsTheSystemsWhileSplit() {
        let columns = KeyboardSplitMeasuredFrames.numberPadColumns
        let measuredWidth = columns[columns.count - 1].x + columns[columns.count - 1].width - columns[0].x
        for gridWidth in gridWidths {
            let scale = KeyboardSplitGeometry.scale(gridWidth: gridWidth)
            let width = KeyboardSplitGeometry.numberPadWidth(gridWidth: gridWidth)
            #expect(abs((width / scale) - measuredWidth) <= KeyboardSplitMeasuredFrames.tolerance)
            #expect(width < gridWidth)
        }
    }

    /// The rows of every page that may split, with the plan of each.
    private func plannedRows(
        fieldKeys: KeyboardFieldKeys,
        showsNextKeyboardKey: Bool,
        showsEmojiKey: Bool
    ) -> [(plan: KeyboardSplitRowPlan, keyCount: Int)] {
        var planned: [(KeyboardSplitRowPlan, Int)] = []
        let pages: [(KeyboardSymbolPage, KeyboardKeysMode)] = [
            (.letters, .full), (.primary, .full), (.alternate, .full), (.primary, .compact),
        ]
        for (page, keysMode) in pages {
            let rows = KeyboardSymbolLayout.rows(
                for: page,
                keysMode: keysMode,
                showsEmojiKey: showsEmojiKey,
                showsNextKeyboardKey: showsNextKeyboardKey,
                fieldKeys: fieldKeys
            )
            for (index, row) in rows.enumerated() {
                planned.append((
                    KeyboardSplitRowPlan.resolve(
                        keys: row,
                        rowIndex: index,
                        rowCount: rows.count,
                        symbolPage: page,
                        keysMode: keysMode,
                        bottomRow: fieldKeys.bottomRow(on: page, keysMode: keysMode, isEmojiSearch: false),
                        letterRows: .current
                    ),
                    row.count
                ))
            }
        }
        return planned
    }

    @Test func everyRowOfEveryPageLaysOutJoinedAndSplitWithinTheGrid() throws {
        let fields: [UIKeyboardType] = [.default, .URL, .webSearch, .emailAddress, .twitter, .numbersAndPunctuation]
        for field in fields {
            for showsNextKeyboardKey in [false, true] {
                for showsEmojiKey in [false, true] {
                    let rows = plannedRows(
                        fieldKeys: KeyboardFieldKeys(keyboardType: field, returnKeyType: .default),
                        showsNextKeyboardKey: showsNextKeyboardKey,
                        showsEmojiKey: showsEmojiKey
                    )
                    for (plan, keyCount) in rows {
                        let comment: Comment = "\(plan) \(field.rawValue) \(showsNextKeyboardKey) \(showsEmojiKey)"
                        for gridWidth in gridWidths {
                            let joined = try #require(plan.spans(isSplit: false, gridWidth: gridWidth, isLandscape: true), comment)
                            let split = try #require(plan.spans(isSplit: true, gridWidth: gridWidth, isLandscape: true), comment)
                            for spans in [joined, split] {
                                #expect(spans.keys.count == keyCount, comment)
                                #expect(spans.keys.allSatisfy { $0.width > 0 && $0.x >= -0.001 && $0.maxX <= gridWidth + 0.001 }, comment)
                                // Keys never overlap, left to right.
                                for (key, next) in zip(spans.keys, spans.keys.dropFirst()) {
                                    #expect(next.x >= key.maxX + KeyboardStyle.keySpacing - 0.001, comment)
                                }
                            }
                            // Joined, a second copy lies exactly on the key it copies; split, it has
                            // left it for the right half.
                            #expect(joined.duplicates.map(\.keyIndex) == split.duplicates.map(\.keyIndex), comment)
                            #expect(plan.duplicatedKeyIndices == split.duplicates.map(\.keyIndex), comment)
                            for duplicate in joined.duplicates {
                                #expect(duplicate.span == joined.keys[duplicate.keyIndex], comment)
                            }
                            for duplicate in split.duplicates {
                                #expect(duplicate.span.x > split.keys[duplicate.keyIndex].maxX, comment)
                                #expect(duplicate.span.maxX <= gridWidth + 0.001, comment)
                            }
                        }
                    }
                }
            }
        }
    }

    @Test func aJoinedPageThatMaySplitLaysOutAsAPageThatNeverSplits() throws {
        let gridWidth = gridWidths[0]
        let letterRows = KeyboardLetterRows.current
        for row in letterRows.rows {
            let joined = try #require(KeyboardSplitRowPlan.letters(row, layoutWidth: letterRows.width)
                .spans(isSplit: false, gridWidth: gridWidth, isLandscape: true))
            let metrics = try #require(KeyboardLayoutGeometry.LetterRowLayout.metrics(
                of: row,
                layoutWidth: letterRows.width,
                rowWidth: gridWidth
            ))
            #expect(joined.keys.map(\.width) == metrics.widths)
            #expect(joined.keys.first?.x == metrics.leadingInset)
            #expect(abs((joined.keys.last?.maxX ?? 0) + metrics.trailingInset - gridWidth) < 0.001)
        }
        let symbols = try #require(KeyboardSplitRowPlan.symbols(keyCount: 7)
            .spans(isSplit: false, gridWidth: gridWidth, isLandscape: true))
        #expect(symbols.keys.map(\.width) == KeyboardLayoutGeometry.ThirdRowLayout.widths(rowWidth: gridWidth))
        for keys in [KeyboardFieldKeys.BottomRow.standard, .webAddress, .webSearch, .email, .socialPost] {
            let bottom = try #require(KeyboardSplitRowPlan.bottom(leadingKeyCount: 2, keys: keys)
                .spans(isSplit: false, gridWidth: gridWidth, isLandscape: true))
            let widths = try #require(KeyboardLayoutGeometry.BottomRowLayout.widths(
                rowWidth: gridWidth,
                keyCount: bottom.keys.count,
                bottomRow: keys,
                isLandscape: true
            ))
            #expect(bottom.keys.map(\.width) == widths)
            #expect(abs((bottom.keys.last?.maxX ?? 0) - gridWidth) < 0.001)
        }
        let even = try #require(KeyboardSplitRowPlan.even(count: 10)
            .spans(isSplit: false, gridWidth: gridWidth, isLandscape: true))
        #expect(abs((even.keys.last?.maxX ?? 0) - gridWidth) < 0.001)
        #expect(Set(even.keys.map(\.width)).count == 1)
    }

    @Test func theKeyboardSplitsOnlyOnAnOpenFoldableInLandscapeWhileTheSettingIsOn() {
        func state(_ display: KeyboardDisplay, landscape: Bool, enabled: Bool = true, active: Bool = true) -> KeyboardSplitState {
            KeyboardSplitState.resolve(display: display, isLandscape: landscape, isEnabled: enabled, isActive: active)
        }
        #expect(state(.openFoldable, landscape: true) == .split)
        #expect(state(.openFoldable, landscape: true, active: false) == .joined)
        #expect(state(.openFoldable, landscape: true, enabled: false) == .unavailable)
        #expect(state(.openFoldable, landscape: false) == .unavailable)
        #expect(state(.standard, landscape: true) == .unavailable)
        #expect(state(.standard, landscape: false) == .unavailable)
        #expect(state(.pad, landscape: true) == .unavailable)
        #expect(state(.pad, landscape: false) == .unavailable)
        #expect(KeyboardSplitState.split.showing(emojiPanel: .closed) == .split)
        #expect(KeyboardSplitState.split.showing(emojiPanel: .browsing) == .unavailable)
        #expect(KeyboardSplitState.joined.showing(emojiPanel: .searching) == .unavailable)
    }
}
