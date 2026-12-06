import Combine
import Foundation
import KeyVoxCore

protocol CloudKeyValueStoring: AnyObject {
    var notificationObject: AnyObject? { get }
    func object(forKey key: String) -> Any?
    func data(forKey key: String) -> Data?
    func set(_ value: Any?, forKey key: String)
    @discardableResult func synchronize() -> Bool
}

extension NSUbiquitousKeyValueStore: CloudKeyValueStoring {
    var notificationObject: AnyObject? { self }
}

@MainActor
final class CloudSyncCoordinator {
    private let ubiquitousStore: any CloudKeyValueStoring
    private let notificationCenter: NotificationCenter
    private let settingsStore: AppSettingsStore
    private let speakReaderLookStore: SpeakReaderLookStore
    private let dictionaryStore: DictionaryStore
    private let defaults: UserDefaults
    private let now: () -> Date
    private let hasExistingLocalInstallation: Bool
    private let forceFreshDictionaryInstall: Bool

    private var cancellables = Set<AnyCancellable>()
    private var externalChangeObserver: NSObjectProtocol?
    private var isApplyingRemoteDictionary = false
    private var isApplyingRemoteTriggerBinding = false
    private var isApplyingRemoteAutoParagraphs = false
    private var isApplyingRemoteListFormatting = false
    private var isApplyingRemoteSpeakReaderLook = false
    private var isApplyingRemoteKeyboardToolbarLayout = false

    init(
        ubiquitousStore: any CloudKeyValueStoring = NSUbiquitousKeyValueStore.default,
        notificationCenter: NotificationCenter = .default,
        settingsStore: AppSettingsStore,
        speakReaderLookStore: SpeakReaderLookStore,
        dictionaryStore: DictionaryStore,
        defaults: UserDefaults,
        hasExistingLocalInstallation: Bool = true,
        forceFreshDictionaryInstall: Bool = false,
        now: @escaping () -> Date = Date.init
    ) {
        self.ubiquitousStore = ubiquitousStore
        self.notificationCenter = notificationCenter
        self.settingsStore = settingsStore
        self.speakReaderLookStore = speakReaderLookStore
        self.dictionaryStore = dictionaryStore
        self.defaults = defaults
        self.hasExistingLocalInstallation = hasExistingLocalInstallation
        self.forceFreshDictionaryInstall = forceFreshDictionaryInstall
        self.now = now

        setupObservers()
        registerForExternalChanges()
        _ = ubiquitousStore.synchronize()
        bootstrap()
    }

    deinit {
        if let externalChangeObserver {
            notificationCenter.removeObserver(externalChangeObserver)
        }
    }

    func processExternalChanges(for changedKeys: [String]) {
        if changedKeys.contains(KeyVoxiCloudKeys.dictionaryPayload)
            || changedKeys.contains(KeyVoxiCloudKeys.dictionaryModifiedAt) {
            applyRemoteDictionaryIfNewer()
        }

        if changedKeys.contains(KeyVoxiCloudKeys.triggerBinding)
            || changedKeys.contains(KeyVoxiCloudKeys.triggerBindingModifiedAt) {
            applyRemoteTriggerBindingIfNewer()
        }

        if changedKeys.contains(KeyVoxiCloudKeys.autoParagraphsEnabled)
            || changedKeys.contains(KeyVoxiCloudKeys.autoParagraphsModifiedAt) {
            applyRemoteAutoParagraphsIfNewer()
        }

        if changedKeys.contains(KeyVoxiCloudKeys.listFormattingEnabled)
            || changedKeys.contains(KeyVoxiCloudKeys.listFormattingModifiedAt) {
            applyRemoteListFormattingIfNewer()
        }

        if changedKeys.contains(KeyVoxiCloudKeys.keyboardToolbarLayout)
            || changedKeys.contains(KeyVoxiCloudKeys.keyboardToolbarLayoutModifiedAt) {
            applyRemoteKeyboardToolbarLayoutIfNewer()
        }

        for setting in SpeakReaderLookCloudSetting.allCases
        where changedKeys.contains(setting.valueKey) || changedKeys.contains(setting.modifiedAtKey) {
            applyRemoteSpeakReaderLookIfNewer(setting)
        }
    }

    private func setupObservers() {
        dictionaryStore.$entries
            .dropFirst()
            .sink { [weak self] entries in
                guard let self, !self.isApplyingRemoteDictionary else { return }
                let modifiedAt = self.now()
                self.setLocalDictionaryModifiedAt(modifiedAt)
                self.pushDictionary(entries: entries, modifiedAt: modifiedAt)
            }
            .store(in: &cancellables)

        settingsStore.$triggerBinding
            .dropFirst()
            .sink { [weak self] value in
                guard let self, !self.isApplyingRemoteTriggerBinding else { return }
                let modifiedAt = self.now()
                self.setLocalTriggerBindingModifiedAt(modifiedAt)
                self.pushSetting(
                    value.rawValue,
                    valueKey: KeyVoxiCloudKeys.triggerBinding,
                    modifiedAtKey: KeyVoxiCloudKeys.triggerBindingModifiedAt,
                    modifiedAt: modifiedAt
                )
            }
            .store(in: &cancellables)

        settingsStore.$autoParagraphsEnabled
            .dropFirst()
            .sink { [weak self] value in
                guard let self, !self.isApplyingRemoteAutoParagraphs else { return }
                let modifiedAt = self.now()
                self.setLocalAutoParagraphsModifiedAt(modifiedAt)
                self.pushSetting(
                    value,
                    valueKey: KeyVoxiCloudKeys.autoParagraphsEnabled,
                    modifiedAtKey: KeyVoxiCloudKeys.autoParagraphsModifiedAt,
                    modifiedAt: modifiedAt
                )
            }
            .store(in: &cancellables)

        settingsStore.$listFormattingEnabled
            .dropFirst()
            .sink { [weak self] value in
                guard let self, !self.isApplyingRemoteListFormatting else { return }
                let modifiedAt = self.now()
                self.setLocalListFormattingModifiedAt(modifiedAt)
                self.pushSetting(
                    value,
                    valueKey: KeyVoxiCloudKeys.listFormattingEnabled,
                    modifiedAtKey: KeyVoxiCloudKeys.listFormattingModifiedAt,
                    modifiedAt: modifiedAt
                )
            }
            .store(in: &cancellables)

        settingsStore.$keyboardToolbarLayout
            .dropFirst()
            .sink { [weak self] layout in
                guard let self, !self.isApplyingRemoteKeyboardToolbarLayout else { return }
                let modifiedAt = self.now()
                self.setLocalKeyboardToolbarLayoutModifiedAt(modifiedAt)
                self.pushSetting(
                    KeyboardToolbarLayoutStorage.rawValue(for: layout),
                    valueKey: KeyVoxiCloudKeys.keyboardToolbarLayout,
                    modifiedAtKey: KeyVoxiCloudKeys.keyboardToolbarLayoutModifiedAt,
                    modifiedAt: modifiedAt
                )
            }
            .store(in: &cancellables)

        for setting in SpeakReaderLookCloudSetting.allCases {
            setting.rawValuePublisher(in: speakReaderLookStore)
                .dropFirst()
                .sink { [weak self] rawValue in
                    guard let self, !self.isApplyingRemoteSpeakReaderLook else { return }
                    let modifiedAt = self.now()
                    self.setLocalSpeakReaderLookModifiedAt(modifiedAt, for: setting)
                    self.pushSetting(
                        rawValue,
                        valueKey: setting.valueKey,
                        modifiedAtKey: setting.modifiedAtKey,
                        modifiedAt: modifiedAt
                    )
                }
                .store(in: &cancellables)
        }
    }

    private func registerForExternalChanges() {
        guard let notificationObject = ubiquitousStore.notificationObject else { return }
        externalChangeObserver = notificationCenter.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: notificationObject,
            queue: .main
        ) { [weak self] notification in
            guard
                let userInfo = notification.userInfo,
                let changedKeys = userInfo[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String]
            else {
                return
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.processExternalChanges(for: changedKeys)
            }
        }
    }

    private func bootstrap() {
        if bootstrapDictionary() {
            recordInstallationIfNeeded()
        }
        bootstrapTriggerBinding()
        bootstrapAutoParagraphs()
        bootstrapListFormatting()
        bootstrapKeyboardToolbarLayout()
        bootstrapSpeakReaderLook()
    }

    private func bootstrapDictionary() -> Bool {
        let localEntries = dictionaryStore.entries
        let hasLocalSnapshot = dictionaryStore.persistedSnapshotModifiedAt != nil
        let localModifiedAt = hasLocalSnapshot ? inferredLocalDictionaryModifiedAt() : nil
        let remotePayload = loadRemoteDictionaryPayload()
        let hasExistingCloudInstallation =
            ubiquitousStore.object(forKey: KeyVoxiCloudKeys.hasInstalledKeyVox) as? Bool == true

        if forceFreshDictionaryInstall {
            return seedInitialKeyVoxEntry(merging: localEntries)
        }

        if !hasExistingLocalInstallation,
           !hasExistingCloudInstallation,
           !hasLocalSnapshot,
           remotePayload == nil {
            return seedInitialKeyVoxEntry(merging: localEntries)
        }

        switch (hasLocalSnapshot, remotePayload) {
        case (false, nil):
            break
        case (true, nil):
            let modifiedAt = localModifiedAt ?? now()
            setLocalDictionaryModifiedAt(modifiedAt)
            pushDictionary(entries: localEntries, modifiedAt: modifiedAt)
        case (false, .some(let payload)):
            applyRemoteDictionary(payload)
        case (true, .some(let payload)):
            let modifiedAt = localModifiedAt!
            setLocalDictionaryModifiedAt(modifiedAt)
            if payload.modifiedAt > modifiedAt {
                applyRemoteDictionary(payload)
            } else if payload.modifiedAt < modifiedAt {
                pushDictionary(entries: localEntries, modifiedAt: modifiedAt)
            }
        }

        return true
    }

    private func seedInitialKeyVoxEntry(merging entries: [DictionaryEntry]) -> Bool {
        let initialEntry = DictionaryInitialEntries.keyVox
        let alreadyContainsKeyVox = entries.contains {
            $0.phrase.compare(initialEntry.phrase, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
        let seededEntries = alreadyContainsKeyVox ? entries : entries + [initialEntry]
        let modifiedAt = now()

        isApplyingRemoteDictionary = true
        defer { isApplyingRemoteDictionary = false }

        do {
            if dictionaryStore.entries != seededEntries {
                try dictionaryStore.replaceAll(entries: seededEntries)
            }
            setLocalDictionaryModifiedAt(modifiedAt)
            pushDictionary(entries: seededEntries, modifiedAt: modifiedAt)
            return true
        } catch {
            return false
        }
    }

    private func recordInstallationIfNeeded() {
        guard ubiquitousStore.object(forKey: KeyVoxiCloudKeys.hasInstalledKeyVox) as? Bool != true else {
            return
        }

        ubiquitousStore.set(true, forKey: KeyVoxiCloudKeys.hasInstalledKeyVox)
        _ = ubiquitousStore.synchronize()
    }

    private func bootstrapTriggerBinding() {
        bootstrapSetting(
            localValue: settingsStore.triggerBinding.rawValue,
            localModifiedAt: inferredLocalTriggerBindingModifiedAt(defaultValue: AppSettingsStore.TriggerBinding.rightOption.rawValue),
            valueKey: KeyVoxiCloudKeys.triggerBinding,
            modifiedAtKey: KeyVoxiCloudKeys.triggerBindingModifiedAt,
            applyRemote: { [weak self] rawValue, modifiedAt in
                self?.applyRemoteTriggerBinding(rawValue: rawValue, modifiedAt: modifiedAt)
            },
            defaultValue: AppSettingsStore.TriggerBinding.rightOption.rawValue
        )
    }

    private func bootstrapAutoParagraphs() {
        bootstrapSetting(
            localValue: settingsStore.autoParagraphsEnabled,
            localModifiedAt: inferredLocalAutoParagraphsModifiedAt(defaultValue: true),
            valueKey: KeyVoxiCloudKeys.autoParagraphsEnabled,
            modifiedAtKey: KeyVoxiCloudKeys.autoParagraphsModifiedAt,
            applyRemote: { [weak self] value, modifiedAt in
                self?.applyRemoteAutoParagraphs(value: value, modifiedAt: modifiedAt)
            },
            defaultValue: true
        )
    }

    private func bootstrapListFormatting() {
        bootstrapSetting(
            localValue: settingsStore.listFormattingEnabled,
            localModifiedAt: inferredLocalListFormattingModifiedAt(defaultValue: true),
            valueKey: KeyVoxiCloudKeys.listFormattingEnabled,
            modifiedAtKey: KeyVoxiCloudKeys.listFormattingModifiedAt,
            applyRemote: { [weak self] value, modifiedAt in
                self?.applyRemoteListFormatting(value: value, modifiedAt: modifiedAt)
            },
            defaultValue: true
        )
    }

    private func bootstrapKeyboardToolbarLayout() {
        bootstrapSetting(
            localValue: KeyboardToolbarLayoutStorage.rawValue(for: settingsStore.keyboardToolbarLayout),
            localModifiedAt: inferredLocalKeyboardToolbarLayoutModifiedAt(),
            valueKey: KeyVoxiCloudKeys.keyboardToolbarLayout,
            modifiedAtKey: KeyVoxiCloudKeys.keyboardToolbarLayoutModifiedAt,
            applyRemote: { [weak self] rawValue, modifiedAt in
                self?.applyRemoteKeyboardToolbarLayout(rawValue: rawValue, modifiedAt: modifiedAt)
            },
            isLocalDefault: isStartingKeyboardToolbarLayout
        )
    }

    private func bootstrapSpeakReaderLook() {
        for setting in SpeakReaderLookCloudSetting.allCases {
            bootstrapSetting(
                localValue: setting.rawValue(in: speakReaderLookStore),
                localModifiedAt: inferredLocalSpeakReaderLookModifiedAt(for: setting),
                valueKey: setting.valueKey,
                modifiedAtKey: setting.modifiedAtKey,
                applyRemote: { [weak self] rawValue, modifiedAt in
                    self?.applyRemoteSpeakReaderLook(setting, rawValue: rawValue, modifiedAt: modifiedAt)
                },
                defaultValue: setting.defaultRawValue
            )
        }
    }

    private func bootstrapSetting(
        localValue: Bool,
        localModifiedAt: Date?,
        valueKey: String,
        modifiedAtKey: String,
        applyRemote: (Bool, Date) -> Void,
        defaultValue: Bool
    ) {
        guard let remoteModifiedAt = ubiquitousStore.object(forKey: modifiedAtKey) as? Date else {
            if let localModifiedAt {
                pushSetting(localValue, valueKey: valueKey, modifiedAtKey: modifiedAtKey, modifiedAt: localModifiedAt)
            } else if localValue != defaultValue {
                let modifiedAt = now()
                updateLocalSettingTimestamp(for: modifiedAtKey, value: modifiedAt)
                pushSetting(localValue, valueKey: valueKey, modifiedAtKey: modifiedAtKey, modifiedAt: modifiedAt)
            }
            return
        }

        guard let remoteValue = ubiquitousStore.object(forKey: valueKey) as? Bool else {
            return
        }

        guard let resolvedLocalModifiedAt = localModifiedAt else {
            if localValue == defaultValue {
                applyRemote(remoteValue, remoteModifiedAt)
            } else {
                let modifiedAt = now()
                updateLocalSettingTimestamp(for: modifiedAtKey, value: modifiedAt)
                pushSetting(localValue, valueKey: valueKey, modifiedAtKey: modifiedAtKey, modifiedAt: modifiedAt)
            }
            return
        }

        updateLocalSettingTimestamp(for: modifiedAtKey, value: resolvedLocalModifiedAt)

        if remoteModifiedAt > resolvedLocalModifiedAt {
            applyRemote(remoteValue, remoteModifiedAt)
        } else if remoteModifiedAt < resolvedLocalModifiedAt {
            pushSetting(localValue, valueKey: valueKey, modifiedAtKey: modifiedAtKey, modifiedAt: resolvedLocalModifiedAt)
        }
    }

    private func bootstrapSetting(
        localValue: String,
        localModifiedAt: Date?,
        valueKey: String,
        modifiedAtKey: String,
        applyRemote: (String, Date) -> Void,
        defaultValue: String
    ) {
        bootstrapSetting(
            localValue: localValue,
            localModifiedAt: localModifiedAt,
            valueKey: valueKey,
            modifiedAtKey: modifiedAtKey,
            applyRemote: applyRemote,
            isLocalDefault: localValue == defaultValue
        )
    }

    private func bootstrapSetting(
        localValue: String,
        localModifiedAt: Date?,
        valueKey: String,
        modifiedAtKey: String,
        applyRemote: (String, Date) -> Void,
        isLocalDefault: Bool
    ) {
        guard let remoteModifiedAt = ubiquitousStore.object(forKey: modifiedAtKey) as? Date else {
            if let localModifiedAt {
                pushSetting(localValue, valueKey: valueKey, modifiedAtKey: modifiedAtKey, modifiedAt: localModifiedAt)
            } else if !isLocalDefault {
                let modifiedAt = now()
                updateLocalSettingTimestamp(for: modifiedAtKey, value: modifiedAt)
                pushSetting(localValue, valueKey: valueKey, modifiedAtKey: modifiedAtKey, modifiedAt: modifiedAt)
            }
            return
        }

        guard let remoteValue = ubiquitousStore.object(forKey: valueKey) as? String else {
            return
        }

        guard let resolvedLocalModifiedAt = localModifiedAt else {
            if isLocalDefault {
                applyRemote(remoteValue, remoteModifiedAt)
            } else {
                let modifiedAt = now()
                updateLocalSettingTimestamp(for: modifiedAtKey, value: modifiedAt)
                pushSetting(localValue, valueKey: valueKey, modifiedAtKey: modifiedAtKey, modifiedAt: modifiedAt)
            }
            return
        }

        updateLocalSettingTimestamp(for: modifiedAtKey, value: resolvedLocalModifiedAt)

        if remoteModifiedAt > resolvedLocalModifiedAt {
            applyRemote(remoteValue, remoteModifiedAt)
        } else if remoteModifiedAt < resolvedLocalModifiedAt {
            pushSetting(localValue, valueKey: valueKey, modifiedAtKey: modifiedAtKey, modifiedAt: resolvedLocalModifiedAt)
        }
    }

    private func applyRemoteDictionaryIfNewer() {
        guard let payload = loadRemoteDictionaryPayload() else { return }
        guard dictionaryStore.persistedSnapshotModifiedAt != nil else {
            applyRemoteDictionary(payload)
            return
        }
        let localModifiedAt = dictionaryModifiedAt() ?? .distantPast
        guard payload.modifiedAt > localModifiedAt else { return }
        applyRemoteDictionary(payload)
    }

    private func applyRemoteDictionary(_ payload: KeyVoxDictionaryCloudPayload) {
        isApplyingRemoteDictionary = true
        defer { isApplyingRemoteDictionary = false }

        do {
            if dictionaryStore.entries != payload.entries
                || dictionaryStore.persistedSnapshotModifiedAt == nil {
                try dictionaryStore.replaceAll(entries: payload.entries)
            }
            setLocalDictionaryModifiedAt(payload.modifiedAt)
        } catch {
            #if DEBUG
            print("[iCloudSync][iOS] Failed to apply remote dictionary payload: \(error)")
            #endif
        }
    }

    private func applyRemoteTriggerBindingIfNewer() {
        guard
            let remoteModifiedAt = ubiquitousStore.object(forKey: KeyVoxiCloudKeys.triggerBindingModifiedAt) as? Date,
            let remoteValue = ubiquitousStore.object(forKey: KeyVoxiCloudKeys.triggerBinding) as? String
        else {
            return
        }

        let localModifiedAt = triggerBindingModifiedAt() ?? .distantPast
        guard remoteModifiedAt > localModifiedAt else { return }
        applyRemoteTriggerBinding(rawValue: remoteValue, modifiedAt: remoteModifiedAt)
    }

    private func applyRemoteTriggerBinding(rawValue: String, modifiedAt: Date) {
        guard let binding = AppSettingsStore.TriggerBinding(rawValue: rawValue) else {
            #if DEBUG
            print("[iCloudSync][iOS] Ignoring invalid remote trigger binding: \(rawValue)")
            #endif
            return
        }

        isApplyingRemoteTriggerBinding = true
        defer { isApplyingRemoteTriggerBinding = false }

        settingsStore.applyCloudTriggerBinding(binding)
        setLocalTriggerBindingModifiedAt(modifiedAt)
    }

    private func applyRemoteAutoParagraphsIfNewer() {
        guard
            let remoteModifiedAt = ubiquitousStore.object(forKey: KeyVoxiCloudKeys.autoParagraphsModifiedAt) as? Date,
            let remoteValue = ubiquitousStore.object(forKey: KeyVoxiCloudKeys.autoParagraphsEnabled) as? Bool
        else {
            return
        }

        let localModifiedAt = autoParagraphsModifiedAt() ?? .distantPast
        guard remoteModifiedAt > localModifiedAt else { return }
        applyRemoteAutoParagraphs(value: remoteValue, modifiedAt: remoteModifiedAt)
    }

    private func applyRemoteAutoParagraphs(value: Bool, modifiedAt: Date) {
        isApplyingRemoteAutoParagraphs = true
        defer { isApplyingRemoteAutoParagraphs = false }

        settingsStore.applyCloudAutoParagraphsEnabled(value)
        setLocalAutoParagraphsModifiedAt(modifiedAt)
    }

    private func applyRemoteListFormattingIfNewer() {
        guard
            let remoteModifiedAt = ubiquitousStore.object(forKey: KeyVoxiCloudKeys.listFormattingModifiedAt) as? Date,
            let remoteValue = ubiquitousStore.object(forKey: KeyVoxiCloudKeys.listFormattingEnabled) as? Bool
        else {
            return
        }

        let localModifiedAt = listFormattingModifiedAt() ?? .distantPast
        guard remoteModifiedAt > localModifiedAt else { return }
        applyRemoteListFormatting(value: remoteValue, modifiedAt: remoteModifiedAt)
    }

    private func applyRemoteListFormatting(value: Bool, modifiedAt: Date) {
        isApplyingRemoteListFormatting = true
        defer { isApplyingRemoteListFormatting = false }

        settingsStore.applyCloudListFormattingEnabled(value)
        setLocalListFormattingModifiedAt(modifiedAt)
    }

    private func applyRemoteKeyboardToolbarLayoutIfNewer() {
        guard
            let remoteModifiedAt = ubiquitousStore.object(forKey: KeyVoxiCloudKeys.keyboardToolbarLayoutModifiedAt) as? Date,
            let remoteValue = ubiquitousStore.object(forKey: KeyVoxiCloudKeys.keyboardToolbarLayout) as? String
        else {
            return
        }

        let localModifiedAt = keyboardToolbarLayoutModifiedAt() ?? .distantPast
        guard remoteModifiedAt > localModifiedAt else { return }
        applyRemoteKeyboardToolbarLayout(rawValue: remoteValue, modifiedAt: remoteModifiedAt)
    }

    /// Applies the whole layout from iCloud; `KeyboardToolbarLayoutStorage` decides what a layout
    /// this version cannot fully use becomes.
    private func applyRemoteKeyboardToolbarLayout(rawValue: String, modifiedAt: Date) {
        isApplyingRemoteKeyboardToolbarLayout = true
        defer { isApplyingRemoteKeyboardToolbarLayout = false }

        settingsStore.applyCloudKeyboardToolbarLayout(KeyboardToolbarLayoutStorage.layout(
            fromRawValue: rawValue,
            isLeftHanded: settingsStore.leftHandedKeyboardLayoutEnabled
        ))
        setLocalKeyboardToolbarLayoutModifiedAt(modifiedAt)
    }

    private func applyRemoteSpeakReaderLookIfNewer(_ setting: SpeakReaderLookCloudSetting) {
        guard
            let remoteModifiedAt = ubiquitousStore.object(forKey: setting.modifiedAtKey) as? Date,
            let remoteValue = ubiquitousStore.object(forKey: setting.valueKey) as? String
        else {
            return
        }

        let localModifiedAt = speakReaderLookModifiedAt(for: setting) ?? .distantPast
        guard remoteModifiedAt > localModifiedAt else { return }
        applyRemoteSpeakReaderLook(setting, rawValue: remoteValue, modifiedAt: remoteModifiedAt)
    }

    private func applyRemoteSpeakReaderLook(
        _ setting: SpeakReaderLookCloudSetting,
        rawValue: String,
        modifiedAt: Date
    ) {
        isApplyingRemoteSpeakReaderLook = true
        defer { isApplyingRemoteSpeakReaderLook = false }

        setting.applyCloudRawValue(rawValue, to: speakReaderLookStore)
        setLocalSpeakReaderLookModifiedAt(modifiedAt, for: setting)
    }

    private func pushDictionary(entries: [DictionaryEntry], modifiedAt: Date) {
        let payload = KeyVoxDictionaryCloudPayload(modifiedAt: modifiedAt, entries: entries)

        do {
            let data = try JSONEncoder().encode(payload)
            ubiquitousStore.set(data, forKey: KeyVoxiCloudKeys.dictionaryPayload)
            ubiquitousStore.set(modifiedAt, forKey: KeyVoxiCloudKeys.dictionaryModifiedAt)
            _ = ubiquitousStore.synchronize()
        } catch {
            #if DEBUG
            print("[iCloudSync][iOS] Failed to encode dictionary payload: \(error)")
            #endif
        }
    }

    private func pushSetting(_ value: Bool, valueKey: String, modifiedAtKey: String, modifiedAt: Date) {
        ubiquitousStore.set(value, forKey: valueKey)
        ubiquitousStore.set(modifiedAt, forKey: modifiedAtKey)
        _ = ubiquitousStore.synchronize()
    }

    private func pushSetting(_ value: String, valueKey: String, modifiedAtKey: String, modifiedAt: Date) {
        ubiquitousStore.set(value, forKey: valueKey)
        ubiquitousStore.set(modifiedAt, forKey: modifiedAtKey)
        _ = ubiquitousStore.synchronize()
    }

    private func loadRemoteDictionaryPayload() -> KeyVoxDictionaryCloudPayload? {
        guard let data = ubiquitousStore.data(forKey: KeyVoxiCloudKeys.dictionaryPayload) else {
            return nil
        }

        do {
            return try JSONDecoder().decode(KeyVoxDictionaryCloudPayload.self, from: data)
        } catch {
            #if DEBUG
            print("[iCloudSync][iOS] Failed to decode remote dictionary payload: \(error)")
            #endif
            return nil
        }
    }

    private func dictionaryModifiedAt() -> Date? {
        defaults.object(forKey: UserDefaultsKeys.iCloud.dictionaryLastModifiedAt) as? Date
    }

    private func setLocalDictionaryModifiedAt(_ value: Date) {
        defaults.set(value, forKey: UserDefaultsKeys.iCloud.dictionaryLastModifiedAt)
    }

    private func triggerBindingModifiedAt() -> Date? {
        defaults.object(forKey: UserDefaultsKeys.iCloud.triggerBindingLastModifiedAt) as? Date
    }

    private func setLocalTriggerBindingModifiedAt(_ value: Date) {
        defaults.set(value, forKey: UserDefaultsKeys.iCloud.triggerBindingLastModifiedAt)
    }

    private func autoParagraphsModifiedAt() -> Date? {
        defaults.object(forKey: UserDefaultsKeys.iCloud.autoParagraphsLastModifiedAt) as? Date
    }

    private func setLocalAutoParagraphsModifiedAt(_ value: Date) {
        defaults.set(value, forKey: UserDefaultsKeys.iCloud.autoParagraphsLastModifiedAt)
    }

    private func listFormattingModifiedAt() -> Date? {
        defaults.object(forKey: UserDefaultsKeys.iCloud.listFormattingLastModifiedAt) as? Date
    }

    private func setLocalListFormattingModifiedAt(_ value: Date) {
        defaults.set(value, forKey: UserDefaultsKeys.iCloud.listFormattingLastModifiedAt)
    }

    private func keyboardToolbarLayoutModifiedAt() -> Date? {
        defaults.object(forKey: UserDefaultsKeys.iCloud.keyboardToolbarLayoutLastModifiedAt) as? Date
    }

    private func setLocalKeyboardToolbarLayoutModifiedAt(_ value: Date) {
        defaults.set(value, forKey: UserDefaultsKeys.iCloud.keyboardToolbarLayoutLastModifiedAt)
    }

    private func speakReaderLookModifiedAt(for setting: SpeakReaderLookCloudSetting) -> Date? {
        defaults.object(forKey: setting.localModifiedAtKey) as? Date
    }

    private func setLocalSpeakReaderLookModifiedAt(_ value: Date, for setting: SpeakReaderLookCloudSetting) {
        defaults.set(value, forKey: setting.localModifiedAtKey)
    }

    private func updateLocalSettingTimestamp(for cloudModifiedAtKey: String, value: Date) {
        switch cloudModifiedAtKey {
        case KeyVoxiCloudKeys.triggerBindingModifiedAt:
            setLocalTriggerBindingModifiedAt(value)
        case KeyVoxiCloudKeys.autoParagraphsModifiedAt:
            setLocalAutoParagraphsModifiedAt(value)
        case KeyVoxiCloudKeys.listFormattingModifiedAt:
            setLocalListFormattingModifiedAt(value)
        case KeyVoxiCloudKeys.keyboardToolbarLayoutModifiedAt:
            setLocalKeyboardToolbarLayoutModifiedAt(value)
        default:
            guard let setting = SpeakReaderLookCloudSetting.allCases.first(where: { $0.modifiedAtKey == cloudModifiedAtKey }) else {
                break
            }
            setLocalSpeakReaderLookModifiedAt(value, for: setting)
        }
    }

    private func inferredLocalDictionaryModifiedAt() -> Date? {
        dictionaryModifiedAt()
            ?? (dictionaryStore.entries.isEmpty ? dictionaryStore.persistedSnapshotModifiedAt : now())
    }

    private func inferredLocalTriggerBindingModifiedAt(defaultValue: String) -> Date? {
        triggerBindingModifiedAt() ?? (settingsStore.triggerBinding.rawValue == defaultValue ? nil : now())
    }

    private func inferredLocalAutoParagraphsModifiedAt(defaultValue: Bool) -> Date? {
        autoParagraphsModifiedAt() ?? (settingsStore.autoParagraphsEnabled == defaultValue ? nil : now())
    }

    private func inferredLocalListFormattingModifiedAt(defaultValue: Bool) -> Date? {
        listFormattingModifiedAt() ?? (settingsStore.listFormattingEnabled == defaultValue ? nil : now())
    }

    private func inferredLocalKeyboardToolbarLayoutModifiedAt() -> Date? {
        keyboardToolbarLayoutModifiedAt()
            ?? (isStartingKeyboardToolbarLayout ? nil : now())
    }

    /// Either starting layout counts as unchanged when no toolbar edit date was saved, so toggling
    /// Left-Handed Number Pad alone never turns an untouched toolbar into a local edit.
    private var isStartingKeyboardToolbarLayout: Bool {
        let layout = settingsStore.keyboardToolbarLayout
        return layout == .starting(isLeftHanded: false) || layout == .starting(isLeftHanded: true)
    }

    private func inferredLocalSpeakReaderLookModifiedAt(for setting: SpeakReaderLookCloudSetting) -> Date? {
        speakReaderLookModifiedAt(for: setting)
            ?? (setting.rawValue(in: speakReaderLookStore) == setting.defaultRawValue ? nil : now())
    }
}
