import Foundation
import XCTest
@testable import KeyVoxCore

final class ListRendererTests: LinguisticAnalyzerTestCase {
    func testRendersMultilineWithLeadInColon() {
        let renderer = ListRenderer()
        let list = DetectedList(
            leadingText: "Here is the plan",
            items: [
                DetectedListItem(spokenIndex: 1, content: "Get dog food"),
                DetectedListItem(spokenIndex: 2, content: "Charge phone"),
            ]
        )

        let rendered = renderer.render(list, mode: .multiline)
        XCTAssertTrue(rendered == "Here is the plan:\n\n1. Get dog food\n2. Charge phone")
    }

    func testRendersSingleLineInlineWithSemicolons() {
        let renderer = ListRenderer()
        let list = DetectedList(
            leadingText: "Tasks",
            items: [
                DetectedListItem(spokenIndex: 1, content: "Call vet"),
                DetectedListItem(spokenIndex: 2, content: "Buy food"),
            ]
        )

        let rendered = renderer.render(list, mode: .singleLineInline)
        XCTAssertTrue(rendered == "Tasks: 1. Call vet; 2. Buy food")
    }
}
