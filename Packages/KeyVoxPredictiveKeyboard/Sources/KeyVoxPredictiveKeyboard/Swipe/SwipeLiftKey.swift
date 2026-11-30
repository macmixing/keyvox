import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Which keys the point a swipe lifts at rules in and out as the last key of the word swiped.
///
/// It ranks only words whose key paths differ in their last key alone (`SwipeWordDecoder`): a
/// word whose last key lies `farDistance` key pitches or more from the lift never ranks above a
/// word ending on a key the swipe lifted on, within `nearDistance` of the lift, however much
/// likelier it is, so a swipe that lifts on one key never ranks a word that ends far from it
/// above a word ending there, which a model that saw few swipes of that word can still read the
/// swipe as. No word moves
/// against a word on other keys, and words whose last keys are neither near nor far keep their
/// order.
///
/// The lift counts only when it lies more than `nearDistance` from where the swipe landed, as a
/// lift nearer the landing may never have left the first key.
///
/// The figures are swipe.futo.org's training swipes', the lift measured from each word's last
/// key's center in key pitches (the key pitch across, the row pitch down): of 251,053 swipes of
/// words of two letters or more, half lift within 0.35 key pitches, nineteen in twenty within
/// about one (`nearDistance`), and one in three hundred three key pitches or more
/// (`farDistance`).
enum SwipeLiftKey {
    struct Settings: Decodable, Sendable, Equatable {
        /// How near the lift, in key pitches, a key's center is for the swipe to have lifted on it.
        let nearDistance: Double
        /// How far from the lift, in key pitches, a last key's center is for its word never to
        /// rank above a word ending on a key the swipe lifted on.
        let farDistance: Double
    }

    /// The keys a swipe lifted on and those too far from its lift, by their index among the
    /// model's keys.
    struct Lift: Equatable {
        let nearKeys: Set<Int>
        let farKeys: Set<Int>
    }

    /// Where `path` lifts among `letters`' keys, in their order, on the keys `keys` lays out; nil
    /// when the path is empty, its lift does not count, or the keys lack one of the letters.
    static func lift(path: [SwipeTouchSample], keys: KeyCenterMap, letters: String, settings: Settings) -> Lift? {
        let inTimeOrder: (EnumeratedSequence<[SwipeTouchSample]>.Element, EnumeratedSequence<[SwipeTouchSample]>.Element) -> Bool = {
            $0.element.timestamp != $1.element.timestamp
                ? $0.element.timestamp < $1.element.timestamp
                : $0.offset < $1.offset
        }
        guard let landing = path.enumerated().min(by: inTimeOrder)?.element.location,
              let lift = path.enumerated().max(by: inTimeOrder)?.element.location,
              keys.pitchDistance(lift, landing) > settings.nearDistance else { return nil }
        var nearKeys: Set<Int> = []
        var farKeys: Set<Int> = []
        for (index, letter) in letters.enumerated() {
            guard let center = keys.center(of: letter) else { return nil }
            let distance = keys.pitchDistance(lift, center)
            if distance <= settings.nearDistance { nearKeys.insert(index) }
            if distance >= settings.farDistance { farKeys.insert(index) }
        }
        return Lift(nearKeys: nearKeys, farKeys: farKeys)
    }
}
