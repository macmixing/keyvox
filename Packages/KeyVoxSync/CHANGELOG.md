# Changelog

All notable changes to `KeyVoxSync` will be documented in this file.

The format loosely follows Keep a Changelog, and the package uses semantic versioning for the shared KeyVox database within the KeyVox monorepo.

---

## [1.1.0] - 2026-12-25

Changes from another writer keep arriving after it deletes a record. The database no longer merges its own saves back into itself, and listeners can wait for another writer's changes only.

### Includes

- Fixed another writer's delete staying unsaved in the view context after a merge, which held back every later change until the next save and then saved the delete a second time.
- Added `KeyVoxDatabase.otherWritersChangesMerged`, which sends only when changes from another writer, such as an iCloud import, were merged. `changesMerged` still sends after the database's own saves too.
- The view context's saves carry a transaction author that is new each time the database opens, and history holding nothing but those saves moves the token on without a merge. Any other save, an unsigned one or one from an earlier run included, is merged as before.

### Notes

- `1.1.0` tracks the merged delete fix.
- `1.1.0` tracks telling the database's own saves apart from another writer's.

---

## [1.0.0] - 2026-12-09

Initial package for the KeyVox database, its storage, and iCloud sync, shared across Apple platforms.

### Includes

- Added `KeyVoxDataLayout` with the versioned `KeyVoxData` model and layout version 1, holding the `Scratch` and `Clip` entities with clip text and Scratch text stored encrypted.
- Added `ScratchRecord` and `ClipRecord`, which store the layout version they were last written with and fetch only records at or below this build's version.
- Added `KeyVoxDatabase`, the main container with persistent history tracking, remote-change notifications, and the object-trump merge policy.
- Added persistent history merging of other writers' changes as remote saves, deferred while there are unsaved edits, with the last merged token saved beside the database.
- Added the 30-day history purge.
- Added `ICloudSync`, a separate iCloud container on the same database that runs while the network is reachable.
- Added the development-build push of the whole layout to the iCloud Development environment.
