# KeyVoxClips

Portable Swift rules for KeyVox Clips, built with only Swift and Foundation.

This package owns the domain models, temporary filters, starring order, clip slots and columns, the order clips show in while one is dragged, automatic look assignment, and starred-clips snapshot format shared across KeyVox clients without depending on UI or storage frameworks.

## What Lives Here

- `Clip`: permanent `UUID` identity, verbatim `text`, `ClipShape`, `ClipColor`, `createdAt`, and `modifiedAt`.
- `ClipShape` defines 12 stored shape identifiers. Declaration order determines the picker order, starting at the microphone side of each row.
- `ClipColor`: 8 stable stored color identifiers mapped to visual colors by host apps.
- `StarredClipOrder`: unbounded ordered list of starred clip identifiers with starring, unstarring, deletion removal, reordering, and arranging the starred clips in an order given from outside (`arranged(as:)`); Scratch takes a place in it under `scratchID` once it, or a starred clip past it, is moved, and sits after the starred clips until then.
- `ClipGridSlots`: where each clip of a run sits, in one column or in two, a run that leads full width giving its first clip a row of its own and one with a trailing place (`trailingIndex`) giving its last clip a row of its own after the others; and the place whose slot is at a row and column.
- `ClipGridColumns`: one column or two, by the width of the screen a Clips drawer is on.
- `ClipReorderArrangement`: the place each clip of a run shows in while one of them is dragged to a new place.
- `ClipLook` and `ClipLookAssigner`: automatic shape and color selection preferring least-used shapes, then least-used colors for the chosen shape, with an injectable `RandomNumberGenerator` for deterministic ties.
- `ClipFilter` matches a look against both optional selections. Toggling a selection replaces or removes it without changing clip data or starred order.
- `ClipFilterOptions` derives each picker's options from the full collection and the other selection, in declaration order. After a collection change it drops missing selections independently and clears a pair whose members survive only on separate clips.
- `StarredClipsSnapshot` and `StarredClipSnapshotItem`: versioned `Codable` format definition for the starred-clips handoff file read by the keyboard: the starred clips in their order, each with its text, shape, and color, and Scratch's text and place among them (`scratchIndex`).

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
