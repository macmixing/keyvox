import Foundation
import XCTest
@testable import KeyVoxClips

final class ClipLookAssignerTests: XCTestCase {
    func testPrefersUnusedShapesBeforeRepeatingAnyShape() {
        var rng = SeededRandomNumberGenerator(seed: 42)
        var clips: [Clip] = []

        for index in 0..<ClipShape.allCases.count {
            let look = ClipLookAssigner.nextLook(forExistingClips: clips, using: &rng)
            clips.append(makeClip(text: "\(index)", look: look))
        }

        XCTAssertEqual(Set(clips.map(\.shape)), Set(ClipShape.allCases))
    }

    func testChoosesSingleRemainingUnusedShapeDeterministically() {
        let unusedShape: ClipShape = .ghost
        let existingClips = ClipShape.allCases
            .filter { $0 != unusedShape }
            .map { makeClip(shape: $0, color: .red) }

        var rng = SeededRandomNumberGenerator(seed: 1)
        let look = ClipLookAssigner.nextLook(forExistingClips: existingClips, using: &rng)

        XCTAssertEqual(look.shape, unusedShape)
    }

    func testPrefersUnusedColorForChosenShape() {
        let existingClips = ClipShape.allCases.map { makeClip(shape: $0, color: .red) }

        var rng = SeededRandomNumberGenerator(seed: 7)
        let look = ClipLookAssigner.nextLook(forExistingClips: existingClips, using: &rng)

        XCTAssertNotEqual(look.color, .red)
    }

    func testColorCountsAreScopedToChosenShape() {
        let targetShape: ClipShape = .diamond
        let unusedColorForTarget: ClipColor = .mint

        var existingClips: [Clip] = []
        // Every non-target shape has 8 clips (so targetShape with 7 clips is uniquely least-used).
        for shape in ClipShape.allCases where shape != targetShape {
            for color in ClipColor.allCases {
                existingClips.append(makeClip(shape: shape, color: color))
            }
        }
        // Target shape uses 7 colors, leaving only .mint unused on .diamond even though .mint is used on all other shapes.
        for color in ClipColor.allCases where color != unusedColorForTarget {
            existingClips.append(makeClip(shape: targetShape, color: color))
        }

        var rng = SeededRandomNumberGenerator(seed: 99)
        let look = ClipLookAssigner.nextLook(forExistingClips: existingClips, using: &rng)

        XCTAssertEqual(look, ClipLook(shape: targetShape, color: unusedColorForTarget))
    }

    func testSequentialAssignmentCoversAllShapeAndColorCombinationsBeforeRepeating() {
        var rng = SeededRandomNumberGenerator(seed: 12345)
        var clips: [Clip] = []
        let totalCombinations = ClipShape.allCases.count * ClipColor.allCases.count

        for index in 0..<totalCombinations {
            let look = ClipLookAssigner.nextLook(forExistingClips: clips, using: &rng)
            clips.append(makeClip(text: "\(index)", look: look))
        }

        let assignedLooks = Set(clips.map { ClipLook(shape: $0.shape, color: $0.color) })
        XCTAssertEqual(assignedLooks.count, totalCombinations)
    }

    func testDeterministicTieBreakingWithInjectedRandomSource() {
        var rngA = SeededRandomNumberGenerator(seed: 2026)
        var rngB = SeededRandomNumberGenerator(seed: 2026)

        var sequenceA: [ClipLook] = []
        var sequenceB: [ClipLook] = []
        var clipsA: [Clip] = []
        var clipsB: [Clip] = []

        for _ in 0..<24 {
            let lookA = ClipLookAssigner.nextLook(forExistingClips: clipsA, using: &rngA)
            let lookB = ClipLookAssigner.nextLook(forExistingClips: clipsB, using: &rngB)
            sequenceA.append(lookA)
            sequenceB.append(lookB)
            clipsA.append(makeClip(look: lookA))
            clipsB.append(makeClip(look: lookB))
        }

        XCTAssertEqual(sequenceA, sequenceB)

        // Different seeds produce varied tie-breaking across all-zero initial candidates.
        var distinctInitialLooks = Set<ClipLook>()
        for seed in UInt64(1)...UInt64(50) {
            var seeded = SeededRandomNumberGenerator(seed: seed)
            distinctInitialLooks.insert(
                ClipLookAssigner.nextLook(forExistingClips: [], using: &seeded)
            )
        }
        XCTAssertGreaterThan(distinctInitialLooks.count, 1)
    }

    func testUserChosenDuplicatesSkipHeavilyUsedShape() {
        let existingClips = (0..<5).map { _ in
            makeClip(shape: .circle, color: .red)
        }

        var rng = SeededRandomNumberGenerator(seed: 55)
        for _ in 0..<11 {
            let look = ClipLookAssigner.nextLook(forExistingClips: existingClips, using: &rng)
            XCTAssertNotEqual(look.shape, .circle)
        }
    }

    private func makeClip(
        text: String = "clip",
        shape: ClipShape,
        color: ClipColor
    ) -> Clip {
        Clip(
            text: text,
            shape: shape,
            color: color,
            createdAt: Date(timeIntervalSince1970: 1_765_000_000)
        )
    }

    private func makeClip(text: String = "clip", look: ClipLook) -> Clip {
        makeClip(text: text, shape: look.shape, color: look.color)
    }
}

private struct SeededRandomNumberGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9e3779b97f4a7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return z ^ (z >> 31)
    }
}
