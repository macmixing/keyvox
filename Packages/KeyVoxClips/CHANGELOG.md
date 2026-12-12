# Changelog

All notable changes to `KeyVoxClips` will be documented in this file.

The format loosely follows Keep a Changelog, and the package uses semantic versioning for shared KeyVox Clips rules within the KeyVox monorepo.

---

## [1.0.0] - 2026-12-07

Initial portable rules package for KeyVox Clips models, starring order, the place a dragged clip lands in a list, where clips sit in one column or two and the order they show in while one is dragged, automatic clip appearance assignment, and the starred-clips snapshot format.

### Includes

- Added `Clip`, preserving exact text content, permanent identity, shape, color, and creation and modification timestamps.
- Added `ClipShape` with 12 stable stored identifiers and plain-string SF Symbol names, and `ClipColor` with 8 stable stored color identifiers.
- `ClipShape` and `ClipColor` are `Identifiable`, each identified by its stable stored identifier.
- Added `StarredClipOrder` to manage an unbounded ordered list of starred clip identifiers with append-on-star, removal on unstar or delete, and reordering.
- Added `StarredClipOrder.arranged(as:)` and `StarredClipsSnapshot.arranged(as:)`, which put the starred clips in a given order, keep the starred clips it does not name after them, and leave out identifiers that are not starred.
- Added `ClipReorderLanding`, the place a clip dragged along a list of evenly spaced clips would land and how far the clips it passes move aside.
- Added `ClipGridSlots`, `ClipGridColumns`, and `ClipReorderArrangement`: where each clip sits in one column or two, a run's first clip alone on its row where it leads full width; how many columns a Clips drawer has by the width of its screen; and the place each clip shows in while one is dragged, shared by every Clips drawer.
- Added `ClipLook` and `ClipLookAssigner` to choose the least-used shape and least-used color for that shape with injectable randomness for deterministic testing.
- Added `StarredClipsSnapshot` and `StarredClipSnapshotItem` as the single Codable definition of the versioned starred-clips handoff file format, which carries the starred clips in their order and Scratch's text (`scratchText`), exactly as written, so the one handoff file gives the keyboard its whole drawer.

### Notes

- `1.0.0` establishes the portable Swift and Foundation boundary for KeyVox Clips rules without UI or persistence dependencies.
