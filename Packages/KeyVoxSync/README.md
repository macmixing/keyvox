# KeyVoxSync

The KeyVox database, its storage, and iCloud sync, shared by every KeyVox app on Apple platforms.

The sync setup knows nothing about any one feature. The package also holds the one KeyVox data layout, because every platform must use the exact same one; the feature code that reads and writes its records stays in each app.

## What Lives Here

- `KeyVoxDataLayout`: the versioned Core Data model (`KeyVoxData.xcdatamodeld`), loaded once and shared by every container, and the layout version this build understands.
- `LayoutVersionedRecord`, `ScratchRecord`, and `ClipRecord`: the record classes for the layout's `Scratch` and `Clip` entities. Every record stores the layout version it was last written with, and each record's `fetchRequest()` returns only records at or below this build's version, so an older app never sees, and so never overwrites, a record a newer app wrote.
- `KeyVoxDatabase`: the main `NSPersistentContainer` the app always reads and writes, with persistent history tracking, remote-change notifications, and the object-trump merge policy. `save()` saves the view context, then merges changes from other writers. `changesMerged` sends after the view context has caught up with the database, its own saves included, and `otherWritersChangesMerged` only when another writer's changes were brought in.
- `PersistentHistoryMerger`: merges other writers' transactions, such as iCloud imports, into the view context as remote saves, only while it has no unsaved edits, and saves the last merged token beside the database (`HistoryTokenFile`). It signs the view context's saves with a transaction author that is new for each instance, so when every new transaction is the view context's own there is nothing to merge and only the token moves on; anything else, an unsigned save or one from an earlier run included, is another writer's.
- `HistoryPurge`: deletes history older than 30 days when the database opens.
- `ICloudSync`: a separate `NSPersistentCloudKitContainer` on the same database file, started while the network is reachable (`NetworkPathWatcher`) and torn down when it drops, on its own queue.
- `ICloudActivityLog`: logs the iCloud account's status when sync starts and whenever it changes, and every setup, import, and export the sync container reports, with its outcome and full error.
- `ICloudContainer`: the one place the iCloud container (`iCloud.com.cueit.keyvox`, private database) is named.
- `ICloudSchemaSetup` (Debug builds only): pushes the whole layout to the iCloud Development environment with `initializeCloudKitSchema` whenever the layout changes.

## Logging

Sync logs to the unified log under the subsystem `com.cueit.keyvox.sync`: the account status, network changes, the sync container starting and stopping, each iCloud setup, import, and export with its outcome, the development schema push, how many history transactions each merge brings in, and failures.

## Why Two Containers

When the app's own context sits on an `NSPersistentCloudKitContainer`, sync work shares that container's store coordinator with the app, so the main thread blocks behind it and the app works poorly offline. The app therefore always uses the plain `KeyVoxDatabase` container, and `ICloudSync` runs beside it on the same file. Changes pass between the two through persistent history: the iCloud container exports what the app saved, and the main container merges what the iCloud container imported. A merge leaves the context with nothing to save: Core Data merges another writer's delete as an unsaved delete, which is discarded, so later changes keep merging and the delete is not saved a second time.

## Layout Rules

Once the layout is in the iCloud Production environment it can only be added to:

- Entity and field names are permanent iCloud names (`Scratch` is `CD_Scratch`, `Clip` is `CD_Clip`).
- Each change is a new model version in `KeyVoxData.xcdatamodeld` that Core Data upgrades automatically, and raises `KeyVoxDataLayout.version` by one.
- Every field is optional or has a default, and no entity has uniqueness constraints.
- Clip text and Scratch text are stored encrypted (`allowsCloudEncryption`).

## What Does Not Live Here

- Feature rules, such as which Scratch wins or how clips are ordered
- UI, localized copy, or App Group paths

## Package Layout

- `Package.swift`: declares the `KeyVoxSync` library product and `KeyVoxSyncTests` target.
- `Sources/KeyVoxSync/Layout/`: the versioned model, its layout version, and the record classes.
- `Sources/KeyVoxSync/Database/`: the main container, store options, history merging, the saved token, and the history purge.
- `Sources/KeyVoxSync/ICloud/`: the iCloud container, its name, the network watcher, the activity log, and the development schema push.
- `Tests/KeyVoxSyncTests/`: XCTest coverage for the layout, the database, history merging, and layout versions.

## Testing

```bash
cd Packages/KeyVoxSync && swift test --scratch-path /tmp/keyvoxsync-test-clean
```
