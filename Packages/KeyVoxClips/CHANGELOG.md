# Changelog

All notable changes to `KeyVoxClips` will be documented in this file.

The format loosely follows Keep a Changelog, and the package uses semantic versioning for shared KeyVox Clips rules within the KeyVox monorepo.

---

## [1.0.0] - 2026-12-07

Initial portable rules package for KeyVox Clips models, starring order, keyboard rotation, automatic clip appearance assignment, and the starred-clips snapshot format.

### Includes

- Added `Clip`, preserving exact text content, permanent identity, shape, color, and creation and modification timestamps.
- Added `ClipShape` with 12 stable stored identifiers and plain-string SF Symbol names, and `ClipColor` with 8 stable stored color identifiers.
- `ClipShape` and `ClipColor` are `Identifiable`, each identified by its stable stored identifier.
- Added `StarredClipOrder` to manage an unbounded ordered list of starred clip identifiers with append-on-star, removal on unstar or delete, and reordering.
- Added `KeyboardRotationItem` and `KeyboardRotation` for cycling starred clips followed by Scratch last, wrapping from Scratch to the first starred clip, and resolving selections when a clip is unstarred or deleted.
- Added `ClipLook` and `ClipLookAssigner` to choose the least-used shape and least-used color for that shape with injectable randomness for deterministic testing.
- Added `StarredClipsSnapshot` and `StarredClipSnapshotItem` as the single Codable definition of the versioned starred-clips handoff file format.

### Notes

- `1.0.0` establishes the portable Swift and Foundation boundary for KeyVox Clips rules without UI or persistence dependencies.
