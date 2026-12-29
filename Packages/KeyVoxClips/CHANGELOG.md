# Changelog

All notable changes to `KeyVoxClips` will be documented in this file.

The format loosely follows Keep a Changelog, and the package uses semantic versioning for shared KeyVox Clips rules within the KeyVox monorepo.

---

## [1.0.1] - 2026-12-24

Arranging a long list of starred clips takes far less work.

### Includes

- Looked identifiers up in sets in `StarredClipOrder.arranged(as:)` instead of scanning the whole order once per clip. The order it gives is unchanged.

### Notes

- `1.0.1` keeps the public API and the starred-clips snapshot format unchanged.

---

## [1.0.0] - (release date)

Initial portable rules package for KeyVox Clips: the clip model, starring order, how clips are laid out and reordered in a drawer, automatic looks, filtering by color and shape, and the starred-clips snapshot format.

### Includes

- `Clip`, preserving exact text, permanent identity, shape, color, and creation and modification times.
- `ClipShape` (12 stable identifiers, each with an outline and a filled SF Symbol name) and `ClipColor` (8 stable identifiers), both `Identifiable` by their stored identifier.
- `StarredClipOrder`: an unbounded ordered list of starred clips with starring at the end of the starred clips (just before Scratch when Scratch is last), removal on unstar or delete, reordering, and `arranged(as:)`, which puts named clips first and keeps the rest in order after them; Scratch takes a place in the order under `scratchID` once it, or a starred clip past it, is moved, after the starred clips until then.
- `ClipGridSlots`, `ClipGridColumns`, and `ClipReorderArrangement`: where each clip sits in one column or two, a last clip optionally on a row of its own, how many columns a drawer has by screen width, and the order clips show in while one is dragged.
- `ClipLook` and `ClipLookAssigner`: the least-used shape, then the least-used color for it, with injectable randomness for deterministic tests.
- `ClipFilter` and `ClipFilterOptions`: one optional color and one optional shape matched together, each picker's available options derived from the other pick, and picks reconciled after the collection changes, without touching clip data or starred order.
- `StarredClipsSnapshot` and `StarredClipSnapshotItem`: the single versioned Codable format of the starred-clips handoff file, with the starred clips in order, Scratch's place among them, and Scratch's text exactly as written, plus `arranged(as:)`.

### Notes

- `1.0.0` establishes the portable Swift and Foundation boundary for KeyVox Clips rules without UI or persistence dependencies.
