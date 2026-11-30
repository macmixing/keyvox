import XCTest
#if canImport(CoreGraphics)
import CoreGraphics
#endif
@testable import KeyVoxPredictiveKeyboard

/// A swipe that lifts on a key never ranks a word ending far from it above a word ending on a key
/// it lifted on, however much likelier the far word is, wherever on the key it lifts, edges
/// included, where without the lift such words do outrank them: the pairs are found from the
/// bundled swipe lexicon itself (`SwipeLiftKey`).
final class SwipeLiftKeyTests: XCTestCase {
    private let keys = KeyCenterMap(geometry: TypingLanguage.english.letterLayout.defaultGeometry)

    func testASwipeLiftingOnAKeyNeverRanksALikelierWordEndingFarFromItAboveOneEndingThere() throws {
        let engine = try PredictiveEngine(language: .english)
        let decoder = try SwipeWordDecoder(language: .english)
        let settings = decoder.settings
        let lifting = try XCTUnwrap(settings.lifting)
        let keyIndex = settings.keyIndex
        func keyPath(of spelling: String) -> [Int]? {
            SwipeLetterForm.keyPath(of: SwipeLetterForm.form(of: spelling), keyIndex: keyIndex, keepsDoubleLetters: settings.keepsDoubleLetters)
        }
        // Each two-key path's likeliest dictionary word's probability.
        var likeliest: [[Int]: Int] = [:]
        for word in try engine.dictionaryWords() where word.isOfferable {
            guard let path = keyPath(of: word.spelling), path.count == 2 else { continue }
            likeliest[path] = max(likeliest[path] ?? -1, word.probability)
        }
        let letters = Array(settings.letters)
        let pitch = keys.pitch
        // On the key: its center and the middle of its right and top edges.
        let offsets = [(0.0, 0.0), (0.5, 0.0), (0.0, -0.5)]
        var swiped = 0
        var moved = 0
        var lost: [String] = []
        for (path, probability) in likeliest {
            guard let first = keys.center(of: letters[path[0]]), let last = keys.center(of: letters[path[1]]) else { continue }
            for (dx, dy) in offsets {
                let lift = CGPoint(x: Double(last.x) + dx * Double(pitch.width), y: Double(last.y) + dy * Double(pitch.height))
                guard keys.pitchDistance(lift, first) > lifting.nearDistance else { continue }
                // The likelier words on the same first key whose last key lies far from the lift.
                let far = likeliest.filter { other, otherProbability in
                    guard other[0] == path[0], other[1] != path[1], otherProbability > probability,
                          let center = keys.center(of: letters[other[1]]) else { return false }
                    return keys.pitchDistance(center, lift) >= lifting.farDistance
                }.map(\.key)
                guard far.isEmpty == false else { continue }
                let samples = (0...12).map { step -> SwipeTouchSample in
                    let along = Double(step) / 12
                    return SwipeTouchSample(
                        location: CGPoint(
                            x: Double(first.x) + Double(lift.x - first.x) * along,
                            y: Double(first.y) + Double(lift.y - first.y) * along
                        ),
                        timestamp: along * 0.2
                    )
                }
                let emissions = try XCTUnwrap(decoder.emissions(for: samples, keys: keys))
                let landingLosses = decoder.landingLosses(path: samples, keys: keys)
                let liftKeys = try XCTUnwrap(decoder.lift(path: samples, keys: keys))
                // Each key path's place, by its best spelling, best first, and the last place a word
                // on the same first key and a key the swipe lifted on takes.
                func ranked(_ liftRule: SwipeLiftKey.Lift?) -> (places: [[Int]: Int], lastNear: Int?) {
                    var places: [[Int]: Int] = [:]
                    let candidates = decoder.candidates(
                        emissions: emissions, personal: nil, contextLift: nil, hasWordsBefore: false,
                        doublingKeys: nil, landingLosses: landingLosses, lift: liftRule
                    )
                    for (place, candidate) in candidates.enumerated() {
                        guard let candidatePath = keyPath(of: candidate.spelling), places[candidatePath] == nil else { continue }
                        places[candidatePath] = place
                    }
                    let lastNear = places.filter { candidatePath, _ in
                        guard candidatePath.count == 2, candidatePath[0] == path[0],
                              let center = keys.center(of: letters[candidatePath[1]]) else { return false }
                        return keys.pitchDistance(center, lift) <= lifting.nearDistance
                    }.values.max()
                    return (places, lastNear)
                }
                let plain = ranked(nil)
                if let lastNear = plain.lastNear, far.contains(where: { (plain.places[$0] ?? Int.max) < lastNear }) {
                    moved += 1
                }
                let (places, nearPlace) = ranked(liftKeys)
                guard let lastNear = nearPlace else { continue }
                swiped += 1
                for other in far where (places[other] ?? Int.max) < lastNear {
                    lost.append("\(String(path.map { letters[$0] })) lifted at (\(dx), \(dy)): \(String(other.map { letters[$0] }))")
                }
            }
        }
        XCTAssertGreaterThan(swiped, 0)
        XCTAssertGreaterThan(moved, 0, "without the lift no far word outranked a word on the key lifted on")
        XCTAssertEqual(lost.sorted(), [], "a likelier word ending far from the lift outranked the word on the key lifted on")
    }
}
