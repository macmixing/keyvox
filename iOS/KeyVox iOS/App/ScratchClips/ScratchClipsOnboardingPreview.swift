import Foundation
import KeyVoxSync

/// A debug launch that walks through Scratch and Clips as someone new to them. For that launch
/// Scratch and Clips read and write a database of their own, made empty each time and kept out of
/// the App Group and iCloud, the guidance remembers nothing from earlier launches, and Clips comes
/// off the keyboard toolbar. The person's own pages, clips and guidance memory are never opened.
/// The keyboard shows the walk-through's clips until a launch without one hands it the person's
/// own again.
struct ScratchClipsOnboardingPreview {
    private static let directoryName = "ScratchClipsOnboardingPreview"
    private static let guidanceSuiteName = "com.cueit.keyvox.scratch-clips-onboarding-preview"

    /// An empty database in the app's temporary folder, which iCloud never sees.
    func makeDatabase() -> AppDatabase {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(Self.directoryName, isDirectory: true)
        try? FileManager.default.removeItem(at: directory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return AppDatabase(storeURL: { KeyVoxDatabase.storeURL(in: directory) }, syncsWithICloud: false)
    }

    /// Guidance memory that starts blank at each launch.
    func makeGuidanceDefaults() -> UserDefaults {
        UserDefaults.standard.removePersistentDomain(forName: Self.guidanceSuiteName)
        return UserDefaults(suiteName: Self.guidanceSuiteName) ?? UserDefaults()
    }

    /// Takes Clips off the keyboard toolbar, where the walk-through puts it back.
    func removeClipsFromToolbar(in settingsStore: AppSettingsStore) {
        guard let layout = settingsStore.keyboardToolbarLayout.removing(.clips) else { return }
        settingsStore.keyboardToolbarLayout = layout
    }

    /// Sets aside the order the keyboard had left for the person's own clips, so the
    /// walk-through's database never takes it. An order left during an earlier walk-through
    /// belongs to that walk-through and is dropped.
    func holdKeyboardOrder(in defaults: UserDefaults) {
        let order = KeyVoxIPCBridge.consumePendingStarredClipOrder() ?? []
        guard defaults.object(forKey: UserDefaultsKeys.App.scratchClipsOnboardingPreviewHeldClipOrder) == nil else { return }
        defaults.set(order.map(\.uuidString), forKey: UserDefaultsKeys.App.scratchClipsOnboardingPreviewHeldClipOrder)
    }

    /// On a launch without a walk-through: drops any order the keyboard left for a walk-through's
    /// clips and gives back the one set aside for the person's own, before the clips load.
    static func returnKeyboardOrder(in defaults: UserDefaults) {
        guard let held = defaults.stringArray(forKey: UserDefaultsKeys.App.scratchClipsOnboardingPreviewHeldClipOrder) else {
            return
        }
        _ = KeyVoxIPCBridge.consumePendingStarredClipOrder()
        let order = held.compactMap(UUID.init(uuidString:))
        if order.isEmpty == false {
            KeyVoxIPCBridge.writePendingStarredClipOrder(order)
        }
        defaults.removeObject(forKey: UserDefaultsKeys.App.scratchClipsOnboardingPreviewHeldClipOrder)
    }
}
