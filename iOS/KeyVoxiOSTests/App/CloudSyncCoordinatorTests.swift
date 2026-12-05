import Foundation
import Testing
@testable import KeyVox_iOS
@testable import KeyVoxCore

@MainActor
struct CloudSyncCoordinatorTests {
    @Test func freshInstallationSeedsKeyVoxAndRecordsInstallation() async throws {
        let harness = try makeHarness(now: makeDate(year: 2026, month: 9, day: 2, hour: 10))
        defer { harness.cleanup() }

        let coordinator = makeCoordinator(
            harness: harness,
            hasExistingLocalInstallation: false
        )
        _ = coordinator

        #expect(harness.dictionaryStore.entries == [DictionaryInitialEntries.keyVox])
        #expect(harness.cloudStore.object(forKey: KeyVoxiCloudKeys.hasInstalledKeyVox) as? Bool == true)
        let payload = try #require(harness.cloudStore.dictionaryPayload())
        #expect(payload.entries == [DictionaryInitialEntries.keyVox])
    }

    @Test func deletedInitialEntryStaysDeletedOnLaterLaunch() async throws {
        let harness = try makeHarness(now: makeDate(year: 2026, month: 9, day: 2, hour: 10))
        defer { harness.cleanup() }

        let initialCoordinator = makeCoordinator(
            harness: harness,
            hasExistingLocalInstallation: false
        )
        _ = initialCoordinator
        harness.dictionaryStore.delete(id: DictionaryInitialEntries.keyVox.id)

        let laterCoordinator = makeCoordinator(
            harness: harness,
            hasExistingLocalInstallation: false
        )
        _ = laterCoordinator

        #expect(harness.dictionaryStore.entries.isEmpty)
        let payload = try #require(harness.cloudStore.dictionaryPayload())
        #expect(payload.entries.isEmpty)
    }

    @Test func existingLocalInstallationNeverReceivesInitialEntry() async throws {
        let harness = try makeHarness(now: makeDate(year: 2026, month: 9, day: 2, hour: 11))
        defer { harness.cleanup() }

        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        #expect(harness.dictionaryStore.entries.isEmpty)
        #expect(harness.cloudStore.dictionaryPayload() == nil)
        #expect(harness.cloudStore.object(forKey: KeyVoxiCloudKeys.hasInstalledKeyVox) as? Bool == true)
    }

    @Test func sharedInstallationFlagPreventsInitialEntryOnFreshLocalInstall() async throws {
        let harness = try makeHarness(now: makeDate(year: 2026, month: 9, day: 2, hour: 12))
        defer { harness.cleanup() }
        harness.cloudStore.seedValue(true, forKey: KeyVoxiCloudKeys.hasInstalledKeyVox)

        let coordinator = makeCoordinator(
            harness: harness,
            hasExistingLocalInstallation: false
        )
        _ = coordinator

        #expect(harness.dictionaryStore.entries.isEmpty)
        #expect(harness.cloudStore.dictionaryPayload() == nil)
    }

    @Test func existingEmptyCloudDictionaryPreventsInitialEntry() async throws {
        let remoteDate = makeDate(year: 2026, month: 9, day: 2, hour: 13)
        let harness = try makeHarness(now: remoteDate)
        defer { harness.cleanup() }
        try harness.cloudStore.seedDictionary(entries: [], modifiedAt: remoteDate)

        let coordinator = makeCoordinator(
            harness: harness,
            hasExistingLocalInstallation: false
        )
        _ = coordinator

        #expect(harness.dictionaryStore.entries.isEmpty)
        #expect(harness.defaults.object(forKey: UserDefaultsKeys.iCloud.dictionaryLastModifiedAt) as? Date == remoteDate)
        #expect(harness.cloudStore.object(forKey: KeyVoxiCloudKeys.hasInstalledKeyVox) as? Bool == true)
    }

    @Test func debugOverrideForcesInitialEntry() async throws {
        let harness = try makeHarness(now: makeDate(year: 2026, month: 9, day: 2, hour: 14))
        defer { harness.cleanup() }
        harness.cloudStore.seedValue(true, forKey: KeyVoxiCloudKeys.hasInstalledKeyVox)

        let coordinator = makeCoordinator(
            harness: harness,
            forceFreshDictionaryInstall: true
        )
        _ = coordinator

        #expect(harness.dictionaryStore.entries == [DictionaryInitialEntries.keyVox])
    }

    @Test func localDictionarySeedsEmptyCloud() async throws {
        let harness = try makeHarness(now: makeDate(year: 2026, month: 3, day: 7, hour: 12))
        defer { harness.cleanup() }
        try harness.dictionaryStore.add(phrase: "Cueboard")

        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator
        try await waitUntil { harness.cloudStore.dictionaryPayload() != nil }

        let payload = try #require(harness.cloudStore.dictionaryPayload())
        #expect(payload.entries.map(\.phrase) == ["Cueboard"])
        #expect(payload.modifiedAt == makeDate(year: 2026, month: 3, day: 7, hour: 12))
    }

    @Test func cloudDictionarySeedsEmptyLocal() async throws {
        let remoteDate = makeDate(year: 2026, month: 3, day: 8, hour: 10)
        let harness = try makeHarness(now: remoteDate)
        defer { harness.cleanup() }
        try harness.cloudStore.seedDictionary(entries: [DictionaryEntry(phrase: "Dom Esposito")], modifiedAt: remoteDate)

        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        #expect(harness.dictionaryStore.entries.map(\.phrase) == ["Dom Esposito"])
        #expect(harness.defaults.object(forKey: UserDefaultsKeys.iCloud.dictionaryLastModifiedAt) as? Date == remoteDate)
    }

    @Test func restoredTimestampWithoutDictionaryDoesNotOverwriteUnavailableCloud() async throws {
        let restoredDate = makeDate(year: 2026, month: 3, day: 8, hour: 11)
        let harness = try makeHarness(now: restoredDate)
        defer { harness.cleanup() }
        harness.defaults.set(restoredDate, forKey: UserDefaultsKeys.iCloud.dictionaryLastModifiedAt)
        harness.cloudStore.seedValue(true, forKey: KeyVoxiCloudKeys.hasInstalledKeyVox)

        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        #expect(harness.dictionaryStore.entries.isEmpty)
        #expect(harness.dictionaryStore.persistedSnapshotModifiedAt == nil)
        #expect(harness.cloudStore.dictionaryPayload() == nil)
    }

    @Test func restoredTimestampWithoutDictionaryAcceptsMatchingCloudSnapshot() async throws {
        let restoredDate = makeDate(year: 2026, month: 3, day: 8, hour: 12)
        let harness = try makeHarness(now: restoredDate)
        defer { harness.cleanup() }
        harness.defaults.set(restoredDate, forKey: UserDefaultsKeys.iCloud.dictionaryLastModifiedAt)
        try harness.cloudStore.seedDictionary(
            entries: [DictionaryInitialEntries.keyVox],
            modifiedAt: restoredDate
        )

        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        #expect(harness.dictionaryStore.entries == [DictionaryInitialEntries.keyVox])
        #expect(harness.dictionaryStore.persistedSnapshotModifiedAt != nil)
    }

    @Test func restoredTimestampWithoutDictionaryAcceptsMatchingCloudSnapshotAfterBootstrap() async throws {
        let restoredDate = makeDate(year: 2026, month: 3, day: 8, hour: 13)
        let harness = try makeHarness(now: restoredDate)
        defer { harness.cleanup() }
        harness.defaults.set(restoredDate, forKey: UserDefaultsKeys.iCloud.dictionaryLastModifiedAt)
        harness.cloudStore.seedValue(true, forKey: KeyVoxiCloudKeys.hasInstalledKeyVox)

        let coordinator = makeCoordinator(harness: harness)
        try harness.cloudStore.seedDictionary(
            entries: [DictionaryInitialEntries.keyVox],
            modifiedAt: restoredDate
        )
        coordinator.processExternalChanges(for: [KeyVoxiCloudKeys.dictionaryPayload])

        #expect(harness.dictionaryStore.entries == [DictionaryInitialEntries.keyVox])
        #expect(harness.dictionaryStore.persistedSnapshotModifiedAt != nil)
    }

    @Test func newerCloudDictionaryWins() async throws {
        let localDate = makeDate(year: 2026, month: 3, day: 7, hour: 8)
        let remoteDate = makeDate(year: 2026, month: 3, day: 9, hour: 8)
        let harness = try makeHarness(now: remoteDate)
        defer { harness.cleanup() }
        try harness.dictionaryStore.add(phrase: "Old Local Phrase")
        harness.defaults.set(localDate, forKey: UserDefaultsKeys.iCloud.dictionaryLastModifiedAt)
        try harness.cloudStore.seedDictionary(entries: [DictionaryEntry(phrase: "New Remote Phrase")], modifiedAt: remoteDate)

        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        #expect(harness.dictionaryStore.entries.map(\.phrase) == ["New Remote Phrase"])
    }

    @Test func olderCloudDictionaryIsIgnored() async throws {
        let localDate = makeDate(year: 2026, month: 3, day: 10, hour: 8)
        let remoteDate = makeDate(year: 2026, month: 3, day: 9, hour: 8)
        let harness = try makeHarness(now: localDate)
        defer { harness.cleanup() }
        try harness.dictionaryStore.add(phrase: "Latest Local Phrase")
        harness.defaults.set(localDate, forKey: UserDefaultsKeys.iCloud.dictionaryLastModifiedAt)
        try harness.cloudStore.seedDictionary(entries: [DictionaryEntry(phrase: "Older Remote Phrase")], modifiedAt: remoteDate)

        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        #expect(harness.dictionaryStore.entries.map(\.phrase) == ["Latest Local Phrase"])
    }

    @Test func malformedCloudDictionaryIsIgnored() async throws {
        let localDate = makeDate(year: 2026, month: 3, day: 10, hour: 8)
        let harness = try makeHarness(now: localDate)
        defer { harness.cleanup() }
        try harness.dictionaryStore.add(phrase: "Local Phrase")
        harness.defaults.set(localDate, forKey: UserDefaultsKeys.iCloud.dictionaryLastModifiedAt)
        harness.cloudStore.seedRaw(Data("broken".utf8), forKey: KeyVoxiCloudKeys.dictionaryPayload)

        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        #expect(harness.dictionaryStore.entries.map(\.phrase) == ["Local Phrase"])
    }

    @Test func lossyCloudDictionarySnapshotIsRejected() async throws {
        let localDate = makeDate(year: 2026, month: 3, day: 10, hour: 8)
        let remoteDate = makeDate(year: 2026, month: 3, day: 11, hour: 8)
        let harness = try makeHarness(now: remoteDate)
        defer { harness.cleanup() }
        try harness.dictionaryStore.add(phrase: "Local Phrase")
        harness.defaults.set(localDate, forKey: UserDefaultsKeys.iCloud.dictionaryLastModifiedAt)
        try harness.cloudStore.seedDictionary(entries: [DictionaryEntry(phrase: " Cueboard "), DictionaryEntry(phrase: "cueboard")], modifiedAt: remoteDate)

        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        #expect(harness.dictionaryStore.entries.map(\.phrase) == ["Local Phrase"])
        #expect(harness.defaults.object(forKey: UserDefaultsKeys.iCloud.dictionaryLastModifiedAt) as? Date == localDate)
    }

    @Test func localDictionaryChangePushesCloud() async throws {
        let now = makeDate(year: 2026, month: 3, day: 7, hour: 15)
        let harness = try makeHarness(now: now)
        defer { harness.cleanup() }
        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        try harness.dictionaryStore.add(phrase: "MiGo Platform")
        try await waitUntil { harness.cloudStore.dictionaryPayload() != nil }

        let payload = try #require(harness.cloudStore.dictionaryPayload())
        #expect(payload.entries.map(\.phrase) == ["MiGo Platform"])
        #expect(payload.modifiedAt == now)
    }

    @Test func remoteDictionaryApplyDoesNotLoopPush() async throws {
        let remoteDate = makeDate(year: 2026, month: 3, day: 11, hour: 9)
        let harness = try makeHarness(now: remoteDate)
        defer { harness.cleanup() }
        try harness.cloudStore.seedDictionary(entries: [DictionaryEntry(phrase: "Remote Only")], modifiedAt: remoteDate)
        harness.cloudStore.resetSetCounts()

        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        #expect(harness.dictionaryStore.entries.map(\.phrase) == ["Remote Only"])
        #expect(harness.cloudStore.setCount(forKey: KeyVoxiCloudKeys.dictionaryPayload) == 0)
    }

    @Test func newerCloudTriggerBindingAppliesLocally() async throws {
        let remoteDate = makeDate(year: 2026, month: 3, day: 12, hour: 10)
        let harness = try makeHarness(now: remoteDate)
        defer { harness.cleanup() }
        harness.cloudStore.seedValue(AppSettingsStore.TriggerBinding.leftCommand.rawValue, forKey: KeyVoxiCloudKeys.triggerBinding)
        harness.cloudStore.seedValue(remoteDate, forKey: KeyVoxiCloudKeys.triggerBindingModifiedAt)

        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        #expect(harness.settingsStore.triggerBinding == .leftCommand)
    }

    @Test func malformedRemoteTriggerBindingIsIgnored() async throws {
        let remoteDate = makeDate(year: 2026, month: 3, day: 12, hour: 10)
        let harness = try makeHarness(now: remoteDate)
        defer { harness.cleanup() }
        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        harness.cloudStore.seedValue("not-a-binding", forKey: KeyVoxiCloudKeys.triggerBinding)
        harness.cloudStore.seedValue(remoteDate, forKey: KeyVoxiCloudKeys.triggerBindingModifiedAt)
        coordinator.processExternalChanges(for: [KeyVoxiCloudKeys.triggerBinding, KeyVoxiCloudKeys.triggerBindingModifiedAt])

        #expect(harness.settingsStore.triggerBinding == .rightOption)
    }

    @Test func localTriggerBindingChangePushesCloud() async throws {
        let now = makeDate(year: 2026, month: 3, day: 12, hour: 13)
        let harness = try makeHarness(now: now)
        defer { harness.cleanup() }
        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        harness.settingsStore.triggerBinding = .leftControl
        try await waitUntil { harness.cloudStore.object(forKey: KeyVoxiCloudKeys.triggerBindingModifiedAt) as? Date == now }

        #expect(harness.cloudStore.object(forKey: KeyVoxiCloudKeys.triggerBinding) as? String == AppSettingsStore.TriggerBinding.leftControl.rawValue)
    }

    @Test func newerCloudAutoParagraphsAppliesLocally() async throws {
        let remoteDate = makeDate(year: 2026, month: 3, day: 12, hour: 9)
        let harness = try makeHarness(now: remoteDate)
        defer { harness.cleanup() }
        harness.cloudStore.seedValue(false, forKey: KeyVoxiCloudKeys.autoParagraphsEnabled)
        harness.cloudStore.seedValue(remoteDate, forKey: KeyVoxiCloudKeys.autoParagraphsModifiedAt)

        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        #expect(harness.settingsStore.autoParagraphsEnabled == false)
    }

    @Test func malformedRemoteAutoParagraphsIsIgnored() async throws {
        let remoteDate = makeDate(year: 2026, month: 3, day: 12, hour: 9)
        let harness = try makeHarness(now: remoteDate)
        defer { harness.cleanup() }
        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        harness.cloudStore.seedValue("nope", forKey: KeyVoxiCloudKeys.autoParagraphsEnabled)
        harness.cloudStore.seedValue(remoteDate, forKey: KeyVoxiCloudKeys.autoParagraphsModifiedAt)
        coordinator.processExternalChanges(for: [KeyVoxiCloudKeys.autoParagraphsEnabled, KeyVoxiCloudKeys.autoParagraphsModifiedAt])

        #expect(harness.settingsStore.autoParagraphsEnabled == true)
    }

    @Test func localAutoParagraphsChangePushesCloud() async throws {
        let now = makeDate(year: 2026, month: 3, day: 12, hour: 12)
        let harness = try makeHarness(now: now)
        defer { harness.cleanup() }
        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        harness.settingsStore.autoParagraphsEnabled = false
        try await waitUntil { harness.cloudStore.object(forKey: KeyVoxiCloudKeys.autoParagraphsModifiedAt) as? Date == now }

        #expect(harness.cloudStore.object(forKey: KeyVoxiCloudKeys.autoParagraphsEnabled) as? Bool == false)
    }

    @Test func newerCloudListFormattingAppliesLocally() async throws {
        let remoteDate = makeDate(year: 2026, month: 3, day: 12, hour: 11)
        let harness = try makeHarness(now: remoteDate)
        defer { harness.cleanup() }
        harness.cloudStore.seedValue(false, forKey: KeyVoxiCloudKeys.listFormattingEnabled)
        harness.cloudStore.seedValue(remoteDate, forKey: KeyVoxiCloudKeys.listFormattingModifiedAt)

        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        #expect(harness.settingsStore.listFormattingEnabled == false)
    }

    @Test func malformedRemoteListFormattingIsIgnored() async throws {
        let remoteDate = makeDate(year: 2026, month: 3, day: 12, hour: 11)
        let harness = try makeHarness(now: remoteDate)
        defer { harness.cleanup() }
        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        harness.cloudStore.seedValue("bad", forKey: KeyVoxiCloudKeys.listFormattingEnabled)
        harness.cloudStore.seedValue(remoteDate, forKey: KeyVoxiCloudKeys.listFormattingModifiedAt)
        coordinator.processExternalChanges(for: [KeyVoxiCloudKeys.listFormattingEnabled, KeyVoxiCloudKeys.listFormattingModifiedAt])

        #expect(harness.settingsStore.listFormattingEnabled == true)
    }

    @Test func localListFormattingChangePushesCloud() async throws {
        let now = makeDate(year: 2026, month: 3, day: 12, hour: 14)
        let harness = try makeHarness(now: now)
        defer { harness.cleanup() }
        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        harness.settingsStore.listFormattingEnabled = false
        try await waitUntil { harness.cloudStore.object(forKey: KeyVoxiCloudKeys.listFormattingModifiedAt) as? Date == now }

        #expect(harness.cloudStore.object(forKey: KeyVoxiCloudKeys.listFormattingEnabled) as? Bool == false)
    }

    @Test(arguments: SpeakReaderLookPreset.allCases)
    func localSpeakReaderLookChangePushesCloud(_ preset: SpeakReaderLookPreset) async throws {
        let now = makeDate(year: 2026, month: 12, day: 3, hour: 9)
        let harness = try makeHarness(now: now)
        defer { harness.cleanup() }
        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        preset.setRawValue(preset.localRawValue, in: harness.speakReaderLookStore)
        try await waitUntil { harness.cloudStore.object(forKey: preset.modifiedAtKey) as? Date == now }

        #expect(harness.cloudStore.object(forKey: preset.valueKey) as? String == preset.localRawValue)
        #expect(harness.defaults.object(forKey: preset.localModifiedAtKey) as? Date == now)
    }

    @Test(arguments: SpeakReaderLookPreset.allCases)
    func newerCloudSpeakReaderLookWinsAtLaunch(_ preset: SpeakReaderLookPreset) async throws {
        let localDate = makeDate(year: 2026, month: 12, day: 1, hour: 9)
        let remoteDate = makeDate(year: 2026, month: 12, day: 2, hour: 9)
        let harness = try makeHarness(now: remoteDate)
        defer { harness.cleanup() }
        preset.setRawValue(preset.localRawValue, in: harness.speakReaderLookStore)
        harness.defaults.set(localDate, forKey: preset.localModifiedAtKey)
        harness.cloudStore.seedValue(preset.remoteRawValue, forKey: preset.valueKey)
        harness.cloudStore.seedValue(remoteDate, forKey: preset.modifiedAtKey)
        harness.cloudStore.resetSetCounts()

        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        #expect(preset.rawValue(in: harness.speakReaderLookStore) == preset.remoteRawValue)
        #expect(harness.defaults.object(forKey: preset.localModifiedAtKey) as? Date == remoteDate)
        #expect(harness.cloudStore.setCount(forKey: preset.valueKey) == 0)
    }

    @Test(arguments: SpeakReaderLookPreset.allCases)
    func newerLocalSpeakReaderLookWinsAtLaunch(_ preset: SpeakReaderLookPreset) async throws {
        let localDate = makeDate(year: 2026, month: 12, day: 2, hour: 9)
        let remoteDate = makeDate(year: 2026, month: 12, day: 1, hour: 9)
        let harness = try makeHarness(now: localDate)
        defer { harness.cleanup() }
        preset.setRawValue(preset.localRawValue, in: harness.speakReaderLookStore)
        harness.defaults.set(localDate, forKey: preset.localModifiedAtKey)
        harness.cloudStore.seedValue(preset.remoteRawValue, forKey: preset.valueKey)
        harness.cloudStore.seedValue(remoteDate, forKey: preset.modifiedAtKey)

        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        #expect(preset.rawValue(in: harness.speakReaderLookStore) == preset.localRawValue)
        #expect(harness.cloudStore.object(forKey: preset.valueKey) as? String == preset.localRawValue)
        #expect(harness.cloudStore.object(forKey: preset.modifiedAtKey) as? Date == localDate)
    }

    @Test(arguments: SpeakReaderLookPreset.allCases)
    func externalSpeakReaderLookChangeAppliesLocally(_ preset: SpeakReaderLookPreset) async throws {
        let remoteDate = makeDate(year: 2026, month: 12, day: 3, hour: 10)
        let harness = try makeHarness(now: remoteDate)
        defer { harness.cleanup() }
        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        harness.cloudStore.seedValue(preset.remoteRawValue, forKey: preset.valueKey)
        harness.cloudStore.seedValue(remoteDate, forKey: preset.modifiedAtKey)
        harness.cloudStore.resetSetCounts()
        coordinator.processExternalChanges(for: [preset.valueKey, preset.modifiedAtKey])

        #expect(preset.rawValue(in: harness.speakReaderLookStore) == preset.remoteRawValue)
        #expect(harness.defaults.object(forKey: preset.localModifiedAtKey) as? Date == remoteDate)
        #expect(harness.cloudStore.setCount(forKey: preset.valueKey) == 0)
    }

    @Test(arguments: SpeakReaderLookPreset.allCases)
    func unknownRemoteSpeakReaderLookFallsBackToDefault(_ preset: SpeakReaderLookPreset) async throws {
        let localDate = makeDate(year: 2026, month: 12, day: 1, hour: 9)
        let remoteDate = makeDate(year: 2026, month: 12, day: 3, hour: 11)
        let harness = try makeHarness(now: remoteDate)
        defer { harness.cleanup() }
        preset.setRawValue(preset.localRawValue, in: harness.speakReaderLookStore)
        harness.defaults.set(localDate, forKey: preset.localModifiedAtKey)
        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        harness.cloudStore.seedValue("not-a-preset", forKey: preset.valueKey)
        harness.cloudStore.seedValue(remoteDate, forKey: preset.modifiedAtKey)
        coordinator.processExternalChanges(for: [preset.valueKey, preset.modifiedAtKey])

        #expect(preset.rawValue(in: harness.speakReaderLookStore) == preset.defaultRawValue)
    }

    @Test func newerCloudKeyboardToolbarLayoutAppliesLocallyAsAWhole() async throws {
        let remoteDate = makeDate(year: 2026, month: 12, day: 5, hour: 10)
        let harness = try makeHarness(now: remoteDate)
        defer { harness.cleanup() }
        let remote = try #require(AppToolbarLayout(startSpaces: [.settings: 7, .speak: 0, .microphone: 3]))
        harness.cloudStore.seedValue(AppToolbarLayoutStorage.rawValue(for: remote), forKey: KeyVoxiCloudKeys.keyboardToolbarLayout)
        harness.cloudStore.seedValue(remoteDate, forKey: KeyVoxiCloudKeys.keyboardToolbarLayoutModifiedAt)

        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        #expect(harness.settingsStore.keyboardToolbarLayout == remote)
    }

    @Test func olderCloudKeyboardToolbarLayoutIsIgnored() async throws {
        let localDate = makeDate(year: 2026, month: 12, day: 5, hour: 12)
        let harness = try makeHarness(now: localDate)
        defer { harness.cleanup() }
        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator
        let local = try #require(AppToolbarLayout.default.removing(.lists))
        harness.settingsStore.keyboardToolbarLayout = local
        try await waitUntil { harness.cloudStore.object(forKey: KeyVoxiCloudKeys.keyboardToolbarLayoutModifiedAt) as? Date == localDate }

        harness.cloudStore.seedValue(AppToolbarLayoutStorage.rawValue(for: .default), forKey: KeyVoxiCloudKeys.keyboardToolbarLayout)
        harness.cloudStore.seedValue(makeDate(year: 2026, month: 12, day: 5, hour: 11), forKey: KeyVoxiCloudKeys.keyboardToolbarLayoutModifiedAt)
        coordinator.processExternalChanges(for: [KeyVoxiCloudKeys.keyboardToolbarLayout, KeyVoxiCloudKeys.keyboardToolbarLayoutModifiedAt])

        #expect(harness.settingsStore.keyboardToolbarLayout == local)
    }

    @Test func localKeyboardToolbarLayoutChangePushesCloud() async throws {
        let now = makeDate(year: 2026, month: 12, day: 5, hour: 13)
        let harness = try makeHarness(now: now)
        defer { harness.cleanup() }
        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator
        let layout = try #require(AppToolbarLayout.default.removing(.speak))

        harness.settingsStore.keyboardToolbarLayout = layout
        try await waitUntil { harness.cloudStore.object(forKey: KeyVoxiCloudKeys.keyboardToolbarLayoutModifiedAt) as? Date == now }

        #expect(harness.cloudStore.object(forKey: KeyVoxiCloudKeys.keyboardToolbarLayout) as? String == AppToolbarLayoutStorage.rawValue(for: layout))
    }

    @Test func remoteKeyboardToolbarLayoutApplyDoesNotLoopPush() async throws {
        let remoteDate = makeDate(year: 2026, month: 12, day: 5, hour: 14)
        let harness = try makeHarness(now: makeDate(year: 2026, month: 12, day: 5, hour: 15))
        defer { harness.cleanup() }
        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator
        let remote = try #require(AppToolbarLayout.default.removing(.vibes))

        harness.cloudStore.seedValue(AppToolbarLayoutStorage.rawValue(for: remote), forKey: KeyVoxiCloudKeys.keyboardToolbarLayout)
        harness.cloudStore.seedValue(remoteDate, forKey: KeyVoxiCloudKeys.keyboardToolbarLayoutModifiedAt)
        coordinator.processExternalChanges(for: [KeyVoxiCloudKeys.keyboardToolbarLayout, KeyVoxiCloudKeys.keyboardToolbarLayoutModifiedAt])

        #expect(harness.settingsStore.keyboardToolbarLayout == remote)
        #expect(harness.cloudStore.setCount(forKey: KeyVoxiCloudKeys.keyboardToolbarLayout) == 0)
        #expect(harness.cloudStore.object(forKey: KeyVoxiCloudKeys.keyboardToolbarLayoutModifiedAt) as? Date == remoteDate)
    }

    @Test func cloudKeyboardToolbarLayoutWithAnUnknownButtonLeavesItsSpaceEmpty() async throws {
        let remoteDate = makeDate(year: 2026, month: 12, day: 5, hour: 16)
        let harness = try makeHarness(now: remoteDate)
        defer { harness.cleanup() }
        let remote = String(decoding: try JSONEncoder().encode([
            AppToolbarButton.settings.rawValue: 0,
            "aButtonFromALaterVersion": 1,
            AppToolbarButton.lists.rawValue: 2,
            AppToolbarButton.microphone.rawValue: 8,
        ]), as: UTF8.self)
        harness.cloudStore.seedValue(remote, forKey: KeyVoxiCloudKeys.keyboardToolbarLayout)
        harness.cloudStore.seedValue(remoteDate, forKey: KeyVoxiCloudKeys.keyboardToolbarLayoutModifiedAt)

        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        #expect(harness.settingsStore.keyboardToolbarLayout.startSpaces == [.settings: 0, .lists: 2, .microphone: 8])
        // The newer device's layout stays in iCloud as it was.
        #expect(harness.cloudStore.object(forKey: KeyVoxiCloudKeys.keyboardToolbarLayout) as? String == remote)
    }

    @Test(arguments: [false, true])
    func untouchedToolbarAfterTogglingLeftHandedDoesNotOverwriteCloudLayout(startedLeftHanded: Bool) async throws {
        let remoteDate = makeDate(year: 2026, month: 12, day: 5, hour: 10)
        let launchDate = makeDate(year: 2026, month: 12, day: 5, hour: 18)
        let harness = try makeHarness(now: launchDate)
        defer { harness.cleanup() }
        // First launch saved the starting layout for `startedLeftHanded`, then only the hand setting changed.
        harness.defaults.set(
            AppToolbarLayoutStorage.rawValue(for: .starting(isLeftHanded: startedLeftHanded)),
            forKey: UserDefaultsKeys.keyboardToolbarLayout
        )
        harness.defaults.set(!startedLeftHanded, forKey: UserDefaultsKeys.leftHandedKeyboardLayoutEnabled)
        let relaunchedSettingsStore = AppSettingsStore(defaults: harness.defaults)
        let remote = try #require(AppToolbarLayout(startSpaces: [.settings: 7, .speak: 0, .microphone: 3]))
        let remoteRawValue = AppToolbarLayoutStorage.rawValue(for: remote)
        harness.cloudStore.seedValue(remoteRawValue, forKey: KeyVoxiCloudKeys.keyboardToolbarLayout)
        harness.cloudStore.seedValue(remoteDate, forKey: KeyVoxiCloudKeys.keyboardToolbarLayoutModifiedAt)

        let coordinator = CloudSyncCoordinator(
            ubiquitousStore: harness.cloudStore,
            notificationCenter: harness.notificationCenter,
            settingsStore: relaunchedSettingsStore,
            speakReaderLookStore: harness.speakReaderLookStore,
            dictionaryStore: harness.dictionaryStore,
            defaults: harness.defaults,
            now: harness.now
        )
        _ = coordinator

        #expect(relaunchedSettingsStore.keyboardToolbarLayout == remote)
        #expect(harness.cloudStore.setCount(forKey: KeyVoxiCloudKeys.keyboardToolbarLayout) == 0)
        #expect(harness.cloudStore.object(forKey: KeyVoxiCloudKeys.keyboardToolbarLayout) as? String == remoteRawValue)
        #expect(harness.cloudStore.object(forKey: KeyVoxiCloudKeys.keyboardToolbarLayoutModifiedAt) as? Date == remoteDate)
    }

    @Test func untouchedToolbarAfterTogglingLeftHandedDoesNotPushToEmptyCloud() async throws {
        let harness = try makeHarness(now: makeDate(year: 2026, month: 12, day: 5, hour: 18))
        defer { harness.cleanup() }
        harness.defaults.set(
            AppToolbarLayoutStorage.rawValue(for: .starting(isLeftHanded: false)),
            forKey: UserDefaultsKeys.keyboardToolbarLayout
        )
        harness.defaults.set(true, forKey: UserDefaultsKeys.leftHandedKeyboardLayoutEnabled)
        let relaunchedSettingsStore = AppSettingsStore(defaults: harness.defaults)

        let coordinator = CloudSyncCoordinator(
            ubiquitousStore: harness.cloudStore,
            notificationCenter: harness.notificationCenter,
            settingsStore: relaunchedSettingsStore,
            speakReaderLookStore: harness.speakReaderLookStore,
            dictionaryStore: harness.dictionaryStore,
            defaults: harness.defaults,
            now: harness.now
        )
        _ = coordinator

        #expect(harness.cloudStore.object(forKey: KeyVoxiCloudKeys.keyboardToolbarLayout) == nil)
        #expect(harness.cloudStore.object(forKey: KeyVoxiCloudKeys.keyboardToolbarLayoutModifiedAt) == nil)
        #expect(harness.defaults.object(forKey: UserDefaultsKeys.iCloud.keyboardToolbarLayoutLastModifiedAt) == nil)
    }

    @Test func emptyEverywhereBootstrapDoesNothing() async throws {
        let harness = try makeHarness(now: makeDate(year: 2026, month: 3, day: 12, hour: 15))
        defer { harness.cleanup() }

        let coordinator = makeCoordinator(harness: harness)
        _ = coordinator

        #expect(harness.cloudStore.storage.count == 1)
        #expect(harness.cloudStore.object(forKey: KeyVoxiCloudKeys.hasInstalledKeyVox) as? Bool == true)
        #expect(harness.dictionaryStore.entries.isEmpty)
        #expect(harness.settingsStore.triggerBinding == .rightOption)
        #expect(harness.settingsStore.autoParagraphsEnabled == true)
        #expect(harness.settingsStore.listFormattingEnabled == true)
    }

    private func makeCoordinator(
        harness: Harness,
        hasExistingLocalInstallation: Bool = true,
        forceFreshDictionaryInstall: Bool = false
    ) -> CloudSyncCoordinator {
        CloudSyncCoordinator(
            ubiquitousStore: harness.cloudStore,
            notificationCenter: harness.notificationCenter,
            settingsStore: harness.settingsStore,
            speakReaderLookStore: harness.speakReaderLookStore,
            dictionaryStore: harness.dictionaryStore,
            defaults: harness.defaults,
            hasExistingLocalInstallation: hasExistingLocalInstallation,
            forceFreshDictionaryInstall: forceFreshDictionaryInstall,
            now: harness.now
        )
    }

    private func makeHarness(now: Date) throws -> Harness {
        let suiteName = "CloudSyncCoordinatorTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)

        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("CloudSyncCoordinatorTests", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)

        let settingsStore = AppSettingsStore(defaults: defaults)
        let dictionaryStore = DictionaryStore(fileManager: .default, baseDirectoryURL: base)

        return Harness(
            defaults: defaults,
            settingsStore: settingsStore,
            speakReaderLookStore: SpeakReaderLookStore(defaults: defaults),
            dictionaryStore: dictionaryStore,
            cloudStore: InMemoryUbiquitousKeyValueStore(),
            notificationCenter: NotificationCenter(),
            now: { now },
            baseDirectoryURL: base,
            defaultsSuiteName: suiteName
        )
    }

    private func makeDate(year: Int, month: Int, day: Int, hour: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return DateComponents(
            calendar: calendar,
            timeZone: calendar.timeZone,
            year: year,
            month: month,
            day: day,
            hour: hour
        ).date!
    }

    private func waitUntil(timeout: TimeInterval = 1.0, condition: @escaping @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() >= deadline {
                Issue.record("Timed out waiting for condition.")
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}

private struct Harness {
    let defaults: UserDefaults
    let settingsStore: AppSettingsStore
    let speakReaderLookStore: SpeakReaderLookStore
    let dictionaryStore: DictionaryStore
    let cloudStore: InMemoryUbiquitousKeyValueStore
    let notificationCenter: NotificationCenter
    let now: () -> Date
    let baseDirectoryURL: URL
    let defaultsSuiteName: String

    func cleanup() {
        if FileManager.default.fileExists(atPath: baseDirectoryURL.path) {
            try? FileManager.default.removeItem(at: baseDirectoryURL)
        }
        defaults.removePersistentDomain(forName: defaultsSuiteName)
    }
}

/// One Speak reader look preset, or whether its dock shows, as the sync tests drive it: its cloud keys, the local key for the
/// date it last changed, and the raw values it syncs as.
nonisolated enum SpeakReaderLookPreset: CaseIterable, Sendable {
    case textSize
    case theme
    case font
    case lineSpacing
    case dockVisibility

    @MainActor var valueKey: String {
        switch self {
        case .textSize: return KeyVoxiCloudKeys.speakReaderTextSize
        case .theme: return KeyVoxiCloudKeys.speakReaderTheme
        case .font: return KeyVoxiCloudKeys.speakReaderFont
        case .lineSpacing: return KeyVoxiCloudKeys.speakReaderLineSpacing
        case .dockVisibility: return KeyVoxiCloudKeys.speakReaderDockVisibility
        }
    }

    @MainActor var modifiedAtKey: String {
        switch self {
        case .textSize: return KeyVoxiCloudKeys.speakReaderTextSizeModifiedAt
        case .theme: return KeyVoxiCloudKeys.speakReaderThemeModifiedAt
        case .font: return KeyVoxiCloudKeys.speakReaderFontModifiedAt
        case .lineSpacing: return KeyVoxiCloudKeys.speakReaderLineSpacingModifiedAt
        case .dockVisibility: return KeyVoxiCloudKeys.speakReaderDockVisibilityModifiedAt
        }
    }

    @MainActor var localModifiedAtKey: String {
        switch self {
        case .textSize: return UserDefaultsKeys.iCloud.speakReaderTextSizeLastModifiedAt
        case .theme: return UserDefaultsKeys.iCloud.speakReaderThemeLastModifiedAt
        case .font: return UserDefaultsKeys.iCloud.speakReaderFontLastModifiedAt
        case .lineSpacing: return UserDefaultsKeys.iCloud.speakReaderLineSpacingLastModifiedAt
        case .dockVisibility: return UserDefaultsKeys.iCloud.speakReaderDockVisibilityLastModifiedAt
        }
    }

    @MainActor var defaultRawValue: String {
        switch self {
        case .textSize: return SpeakReaderTextSize.default.rawValue
        case .theme: return SpeakReaderTheme.default.rawValue
        case .font: return SpeakReaderFont.default.rawValue
        case .lineSpacing: return SpeakReaderLineSpacing.default.rawValue
        case .dockVisibility: return SpeakReaderDockVisibility.default.rawValue
        }
    }

    /// A choice other than the default, made on this device.
    @MainActor var localRawValue: String {
        switch self {
        case .textSize: return SpeakReaderTextSize.large.rawValue
        case .theme: return SpeakReaderTheme.paper.rawValue
        case .font: return SpeakReaderFont.newYork.rawValue
        case .lineSpacing: return SpeakReaderLineSpacing.relaxed.rawValue
        case .dockVisibility: return SpeakReaderDockVisibility.hidden.rawValue
        }
    }

    /// A choice other than the local one, made on another device: other than the default too,
    /// except for the dock, which has only two choices.
    @MainActor var remoteRawValue: String {
        switch self {
        case .textSize: return SpeakReaderTextSize.extraSmall.rawValue
        case .theme: return SpeakReaderTheme.night.rawValue
        case .font: return SpeakReaderFont.system.rawValue
        case .lineSpacing: return SpeakReaderLineSpacing.compact.rawValue
        case .dockVisibility: return SpeakReaderDockVisibility.shown.rawValue
        }
    }

    @MainActor func rawValue(in store: SpeakReaderLookStore) -> String {
        switch self {
        case .textSize: return store.textSize.rawValue
        case .theme: return store.theme.rawValue
        case .font: return store.font.rawValue
        case .lineSpacing: return store.lineSpacing.rawValue
        case .dockVisibility: return store.dockVisibility.rawValue
        }
    }

    @MainActor func setRawValue(_ rawValue: String, in store: SpeakReaderLookStore) {
        switch self {
        case .textSize: store.textSize = SpeakReaderTextSize(rawValue: rawValue)!
        case .theme: store.theme = SpeakReaderTheme(rawValue: rawValue)!
        case .font: store.font = SpeakReaderFont(rawValue: rawValue)!
        case .lineSpacing: store.lineSpacing = SpeakReaderLineSpacing(rawValue: rawValue)!
        case .dockVisibility: store.dockVisibility = SpeakReaderDockVisibility(rawValue: rawValue)!
        }
    }
}

private final class InMemoryUbiquitousKeyValueStore: CloudKeyValueStoring {
    var notificationObject: AnyObject? { nil }

    var storage: [String: Any] = [:]
    private var setCounts: [String: Int] = [:]

    func object(forKey key: String) -> Any? {
        storage[key]
    }

    func data(forKey key: String) -> Data? {
        storage[key] as? Data
    }

    func set(_ value: Any?, forKey key: String) {
        storage[key] = value
        setCounts[key, default: 0] += 1
    }

    func synchronize() -> Bool {
        true
    }

    @MainActor
    func seedDictionary(entries: [DictionaryEntry], modifiedAt: Date) throws {
        let payload = KeyVoxDictionaryCloudPayload(modifiedAt: modifiedAt, entries: entries)
        storage[KeyVoxiCloudKeys.dictionaryPayload] = try JSONEncoder().encode(payload)
        storage[KeyVoxiCloudKeys.dictionaryModifiedAt] = modifiedAt
    }

    func seedValue(_ value: Any, forKey key: String) {
        storage[key] = value
    }

    func seedRaw(_ value: Any, forKey key: String) {
        storage[key] = value
    }

    func dictionaryPayload() -> KeyVoxDictionaryCloudPayload? {
        guard let data = storage[KeyVoxiCloudKeys.dictionaryPayload] as? Data else { return nil }
        return try? JSONDecoder().decode(KeyVoxDictionaryCloudPayload.self, from: data)
    }

    func setCount(forKey key: String) -> Int {
        setCounts[key, default: 0]
    }

    func resetSetCounts() {
        setCounts.removeAll()
    }
}

/// The containing app's toolbar types; the test target compiles its own copies for the keyboard.
private typealias AppToolbarLayout = KeyVox_iOS.KeyboardToolbarLayout
private typealias AppToolbarLayoutStorage = KeyVox_iOS.KeyboardToolbarLayoutStorage
private typealias AppToolbarButton = KeyVox_iOS.KeyboardToolbarButton
