# KeyVoxClips

Portable Swift rules for KeyVox Clips, built with only Swift and Foundation.

This package owns the domain models, starring order, keyboard rotation, automatic look assignment, and starred-clips snapshot format shared across KeyVox clients without depending on UI or storage frameworks.

## What Lives Here

- `Clip`: permanent `UUID` identity, verbatim `text`, `ClipShape`, `ClipColor`, `createdAt`, and `modifiedAt`.
- `ClipShape`: 12 stable stored shape identifiers with plain-string SF Symbol names.
- `ClipColor`: 8 stable stored color identifiers mapped to visual colors by host apps.
- `StarredClipOrder`: unbounded ordered list of starred clip identifiers with starring, unstarring, deletion removal, and reordering.
- `KeyboardRotationItem` and `KeyboardRotation`: ID-based keyboard rotation placing starred clips in starred order followed by Scratch last, wrap-around stepping, and selection resolution after unstar or deletion.
- `ClipLook` and `ClipLookAssigner`: automatic shape and color selection preferring least-used shapes, then least-used colors for the chosen shape, with an injectable `RandomNumberGenerator` for deterministic ties.
- `StarredClipsSnapshot` and `StarredClipSnapshotItem`: versioned `Codable` format definition for the starred-clips handoff file read by the keyboard.

## What Does Not Live Here

- UI components, display names, localized copy, or color palettes
- File I/O, App Group containers, database engines, or sync coordinators

## Package Layout

- `Package.swift`: declares the `KeyVoxClips` library product and `KeyVoxClipsTests` target.
- `Sources/KeyVoxClips/`: one-job domain models and rule types.
- `Tests/KeyVoxClipsTests/`: XCTest unit coverage for every rule.

## Testing

```bash
cd Packages/KeyVoxClips && swift test --scratch-path /tmp/keyvoxclips-test-clean
```
