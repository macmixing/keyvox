import CoreFoundation
import Foundation

enum KeyVoxIPCLiveMeterSignalState: UInt8, Equatable {
    case dead = 0
    case quiet = 1
    case active = 2
}

struct KeyVoxIPCLiveMeterSnapshot: Equatable {
    let level: Float
    let signalState: KeyVoxIPCLiveMeterSignalState
    let sequence: UInt32
    let timestamp: TimeInterval
}

enum KeyVoxTTSState: String, Codable, Equatable {
    case idle
    case preparing
    case generating
    case playing
    case finished
    case error
}

struct KeyVoxStyleRewriteIPCRequest: Codable, Equatable {
    let id: UUID
    let styleIdentifier: String
    let baseText: String
    let languageCode: String?
    let createdAt: Date

    init(
        id: UUID,
        styleIdentifier: String,
        baseText: String,
        languageCode: String? = nil,
        createdAt: Date
    ) {
        self.id = id
        self.styleIdentifier = styleIdentifier
        self.baseText = baseText
        self.languageCode = languageCode
        self.createdAt = createdAt
    }
}

/// Asks for the model of a restyle that is likely to be requested in a moment.
struct KeyVoxStyleRewriteIPCPreparation: Codable, Equatable {
    let styleIdentifier: String
    let createdAt: Date
}

struct KeyVoxStyleRewriteIPCResponse: Codable, Equatable {
    let id: UUID
    let text: String?
    let duration: TimeInterval
    let applied: Bool
    let chunkCount: Int
    let errorMessage: String?
}

enum KeyVoxIPCBridge {
    static let appGroupID = "group.com.cueit.keyvox"
    static let keyboardBundleIdentifier = "com.cueit.keyvox.ios.keyboard"
    
    // MARK: - Keys
    enum Key {
        static let recordingState = "recordingState"
        static let recordingStateTimestamp = "recordingState_timestamp"
        static let transcription = "latestTranscription"
        static let transcriptionID = "latestTranscriptionID"
        static let transcriptionStyleIdentifier = "latestTranscriptionStyleIdentifier"
        static let transcriptionIsFromEarlierDictation = "latestTranscriptionIsFromEarlierDictation"
        static let sessionTimestamp = "session_timestamp"
        static let sessionHasBluetoothAudioRoute = "sessionHasBluetoothAudioRoute"
        static let appActiveTimestamp = "appActive_timestamp"
        static let recentTTSPlaybackTimestamp = "recentTTSPlayback_timestamp"
        static let ttsState = "ttsState"
        static let ttsStateTimestamp = "ttsState_timestamp"
        static let ttsIsPaused = "ttsIsPaused"
        static let ttsPlaybackProgress = "ttsPlaybackProgress"
        static let ttsErrorMessage = "ttsErrorMessage"
        static let keyboardOnboardingPresentationTimestamp = "keyboardOnboardingPresentation_timestamp"
        static let keyboardOnboardingAccessTimestamp = "keyboardOnboardingAccess_timestamp"
        static let keyboardOnboardingHasFullAccess = "keyboardOnboardingHasFullAccess"
        static let pendingURLRoute = "pendingURLRoute"
        static let latestDictationArtifactData = "KeyVox.StyleRewrite.LatestDictationArtifactData"
        static let pendingStyleRewriteRequestData = "KeyVox.StyleRewrite.PendingRequestData"
        static let pendingStyleRewritePreparationData = "KeyVox.StyleRewrite.PendingPreparationData"
        static let pendingStyleRewriteResponseData = "KeyVox.StyleRewrite.PendingResponseData"
        static let pendingStarredClipOrder = "KeyVox.Clips.PendingStarredClipOrder"
    }

    private enum LiveMeterPacket {
        static let version: UInt8 = 1
        static let byteCount = 20
        static let fileName = "live-meter-state.bin"
    }
    
    // MARK: - Notifications
    enum Notification {
        static let startRecording = "com.cueit.keyvox.startRecording"
        static let stopRecording = "com.cueit.keyvox.stopRecording"
        static let cancelRecording = "com.cueit.keyvox.cancelRecording"
        static let disableSession = "com.cueit.keyvox.disableSession"
        static let recordingStarted = "com.cueit.keyvox.recordingStarted"
        static let recordingStartFailed = "com.cueit.keyvox.recordingStartFailed"
        static let transcribingStarted = "com.cueit.keyvox.transcribingStarted"
        static let transcriptionReady = "com.cueit.keyvox.transcriptionReady"
        static let noSpeech = "com.cueit.keyvox.noSpeech"
        static let startTTS = "com.cueit.keyvox.startTTS"
        static let stopTTS = "com.cueit.keyvox.stopTTS"
        static let pauseTTS = "com.cueit.keyvox.pauseTTS"
        static let resumeTTS = "com.cueit.keyvox.resumeTTS"
        static let ttsPreparing = "com.cueit.keyvox.ttsPreparing"
        static let ttsPlaying = "com.cueit.keyvox.ttsPlaying"
        static let ttsPaused = "com.cueit.keyvox.ttsPaused"
        static let ttsResumed = "com.cueit.keyvox.ttsResumed"
        static let ttsFinished = "com.cueit.keyvox.ttsFinished"
        static let ttsStopped = "com.cueit.keyvox.ttsStopped"
        static let ttsFailed = "com.cueit.keyvox.ttsFailed"
        static let pendingURLRouteReady = "com.cueit.keyvox.pendingURLRouteReady"
        static let vibeSelectionChanged = "com.cueit.keyvox.vibeSelectionChanged"
        static let listFormattingChanged = "com.cueit.keyvox.listFormattingChanged"
        static let autoParagraphsChanged = "com.cueit.keyvox.autoParagraphsChanged"
        static let autoCapitalizationChanged = "com.cueit.keyvox.autoCapitalizationChanged"
        static let autoCorrectionChanged = "com.cueit.keyvox.autoCorrectionChanged"
        static let styleRewritePreparationRequested = "com.cueit.keyvox.styleRewritePreparationRequested"
        static let styleRewriteRequested = "com.cueit.keyvox.styleRewriteRequested"
        static let starredClipOrderChanged = "com.cueit.keyvox.starredClipOrderChanged"
    }
    
    static let heartbeatFreshnessWindow: TimeInterval = 5 // 5 seconds (active heartbeat is 1Hz)
    static let recordingStartFailureDisplayDuration: TimeInterval = 2
    static let recentTTSWarmStartWindow: TimeInterval = 8
    
    static var defaults: UserDefaults? {
        let d = UserDefaults(suiteName: appGroupID)
        return d
    }

    private static let liveMeterLock = NSLock()
    private static var liveMeterSequence: UInt32 = 0
    
    // MARK: - Write (Main App)
    
    static func setSessionActive() {
        let d = defaults
        let timestamp = Date().timeIntervalSince1970
        d?.set(timestamp, forKey: Key.sessionTimestamp)
        log("setSessionActive ts=\(String(format: "%.3f", timestamp))")
    }

    static func setSessionHasBluetoothAudioRoute(_ hasBluetoothAudioRoute: Bool) {
        defaults?.set(hasBluetoothAudioRoute, forKey: Key.sessionHasBluetoothAudioRoute)
    }

    static func clearSessionActive() {
        let d = defaults
        d?.removeObject(forKey: Key.sessionTimestamp)
        d?.removeObject(forKey: Key.sessionHasBluetoothAudioRoute)
        lastHeartbeatUpdateTime = 0
        log("clearSessionActive")
    }

    /// Records whether the app is in front, where it can take a keyboard dictation itself.
    static func setAppActive(_ isActive: Bool) {
        if isActive {
            defaults?.set(Date().timeIntervalSince1970, forKey: Key.appActiveTimestamp)
        } else {
            defaults?.removeObject(forKey: Key.appActiveTimestamp)
        }
    }

    /// Keeps the app's in-front mark fresh while it is set, so one left behind by an app that
    /// stopped running without leaving the front goes stale.
    static func refreshAppActive() {
        guard defaults?.object(forKey: Key.appActiveTimestamp) != nil else { return }
        setAppActive(true)
    }

    static func setRecordingState(_ state: String) {
        let d = defaults
        d?.set(state, forKey: Key.recordingState)
        d?.set(Date().timeIntervalSince1970, forKey: Key.recordingStateTimestamp)
        
    }
    
    static func setTranscription(
        _ text: String,
        id: UUID? = nil,
        styleIdentifier: String? = nil
    ) {
        let d = defaults
        d?.set(text, forKey: Key.transcription)
        if let id {
            d?.set(id.uuidString, forKey: Key.transcriptionID)
        } else {
            d?.removeObject(forKey: Key.transcriptionID)
        }
        if let styleIdentifier {
            d?.set(styleIdentifier, forKey: Key.transcriptionStyleIdentifier)
        } else {
            d?.removeObject(forKey: Key.transcriptionStyleIdentifier)
        }
        d?.removeObject(forKey: Key.transcriptionIsFromEarlierDictation)
    }

    /// Marks the latest transcription as an earlier dictation's when a new dictation starts, so
    /// the new dictation's result is never taken from it, while it stays the latest transcription
    /// until a new one replaces it.
    static func markTranscriptionFromEarlierDictation() {
        defaults?.set(true, forKey: Key.transcriptionIsFromEarlierDictation)
    }

    static func clearTransientOperationState() {
        let d = defaults
        d?.removeObject(forKey: Key.recordingState)
        d?.removeObject(forKey: Key.recordingStateTimestamp)
        clearLiveMeter()
    }

    static func setTTSState(_ state: KeyVoxTTSState, errorMessage: String? = nil) {
        defaults?.set(state.rawValue, forKey: Key.ttsState)
        defaults?.set(Date().timeIntervalSince1970, forKey: Key.ttsStateTimestamp)

        if let errorMessage, !errorMessage.isEmpty {
            defaults?.set(errorMessage, forKey: Key.ttsErrorMessage)
        } else {
            defaults?.removeObject(forKey: Key.ttsErrorMessage)
        }
    }

    static func setTTSIsPaused(_ isPaused: Bool) {
        defaults?.set(isPaused, forKey: Key.ttsIsPaused)
    }

    static func setTTSPlaybackProgress(_ progress: Double) {
        defaults?.set(min(max(progress, 0), 1), forKey: Key.ttsPlaybackProgress)
    }

    private static func log(_ message: String) {
        #if DEBUG
        NSLog("[KeyVoxIPCBridge] %@", message)
        #endif
    }

    static func postDarwinNotification(named name: String) {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterPostNotification(center, CFNotificationName(name as CFString), nil, nil, true)
    }

    static func clearTTSState() {
        defaults?.removeObject(forKey: Key.ttsState)
        defaults?.removeObject(forKey: Key.ttsStateTimestamp)
        defaults?.removeObject(forKey: Key.ttsIsPaused)
        defaults?.removeObject(forKey: Key.ttsPlaybackProgress)
        defaults?.removeObject(forKey: Key.ttsErrorMessage)
    }

    static func markRecentTTSPlayback() {
        defaults?.set(Date().timeIntervalSince1970, forKey: Key.recentTTSPlaybackTimestamp)
    }

    static func clearRecentTTSPlayback() {
        defaults?.removeObject(forKey: Key.recentTTSPlaybackTimestamp)
    }

    static func writeTTSRequest(_ request: KeyVoxTTSRequest, fileManager: FileManager = .default) {
        guard let requestURL = ttsRequestURL(fileManager: fileManager) else { return }
        try? fileManager.createDirectory(
            at: requestURL.deletingLastPathComponent(),
            withIntermediateDirectories: true,
            attributes: nil
        )

        guard let data = try? JSONEncoder().encode(request) else { return }
        try? data.write(to: requestURL, options: .atomic)
    }

    static func readTTSRequest(fileManager: FileManager = .default) -> KeyVoxTTSRequest? {
        guard let requestURL = ttsRequestURL(fileManager: fileManager),
              let data = try? Data(contentsOf: requestURL) else {
            return nil
        }

        return try? JSONDecoder().decode(KeyVoxTTSRequest.self, from: data)
    }

    static func clearTTSRequest(fileManager: FileManager = .default) {
        guard let requestURL = ttsRequestURL(fileManager: fileManager) else { return }
        try? fileManager.removeItem(at: requestURL)
    }

    static func writeStyleRewritePreparation(_ preparation: KeyVoxStyleRewriteIPCPreparation) {
        guard let data = try? JSONEncoder().encode(preparation) else { return }
        defaults?.set(data, forKey: Key.pendingStyleRewritePreparationData)
        postDarwinNotification(named: Notification.styleRewritePreparationRequested)
    }

    static func consumeStyleRewritePreparation() -> KeyVoxStyleRewriteIPCPreparation? {
        guard let data = defaults?.data(forKey: Key.pendingStyleRewritePreparationData),
              let preparation = try? JSONDecoder().decode(KeyVoxStyleRewriteIPCPreparation.self, from: data) else {
            return nil
        }

        defaults?.removeObject(forKey: Key.pendingStyleRewritePreparationData)
        return preparation
    }

    static func writeStyleRewriteRequest(_ request: KeyVoxStyleRewriteIPCRequest) {
        guard let data = try? JSONEncoder().encode(request) else { return }
        defaults?.removeObject(forKey: Key.pendingStyleRewriteResponseData)
        defaults?.set(data, forKey: Key.pendingStyleRewriteRequestData)
        postDarwinNotification(named: Notification.styleRewriteRequested)
    }

    static func consumeStyleRewriteRequest() -> KeyVoxStyleRewriteIPCRequest? {
        guard let data = defaults?.data(forKey: Key.pendingStyleRewriteRequestData),
              let request = try? JSONDecoder().decode(KeyVoxStyleRewriteIPCRequest.self, from: data) else {
            return nil
        }

        defaults?.removeObject(forKey: Key.pendingStyleRewriteRequestData)
        return request
    }

    static func writeStyleRewriteResponse(_ response: KeyVoxStyleRewriteIPCResponse) {
        guard let data = try? JSONEncoder().encode(response) else { return }
        defaults?.set(data, forKey: Key.pendingStyleRewriteResponseData)
    }

    static func currentStyleRewriteResponse() -> KeyVoxStyleRewriteIPCResponse? {
        guard let data = defaults?.data(forKey: Key.pendingStyleRewriteResponseData) else {
            return nil
        }

        return try? JSONDecoder().decode(KeyVoxStyleRewriteIPCResponse.self, from: data)
    }

    static func clearStyleRewriteResponse() {
        defaults?.removeObject(forKey: Key.pendingStyleRewriteResponseData)
    }

    static func writePendingURLRoute(_ urlString: String) {
        defaults?.set(urlString, forKey: Key.pendingURLRoute)
        postDarwinNotification(named: Notification.pendingURLRouteReady)
    }

    static func publishVibeSelectionChanged() {
        postDarwinNotification(named: Notification.vibeSelectionChanged)
    }

    static func publishListFormattingChanged() {
        postDarwinNotification(named: Notification.listFormattingChanged)
    }

    static func publishAutoParagraphsChanged() {
        postDarwinNotification(named: Notification.autoParagraphsChanged)
    }

    static func publishAutoCapitalizationChanged() {
        postDarwinNotification(named: Notification.autoCapitalizationChanged)
    }

    static func publishAutoCorrectionChanged() {
        postDarwinNotification(named: Notification.autoCorrectionChanged)
    }

    static func consumePendingURLRoute() -> URL? {
        guard let urlString = defaults?.string(forKey: Key.pendingURLRoute) else {
            return nil
        }

        defaults?.removeObject(forKey: Key.pendingURLRoute)
        return URL(string: urlString)
    }

    static func writeLiveMeter(level: Float, signalState: KeyVoxIPCLiveMeterSignalState) {
        guard let url = liveMeterFileURL() else { return }

        liveMeterLock.lock()
        liveMeterSequence &+= 1
        let sequence = liveMeterSequence
        liveMeterLock.unlock()

        var data = Data(capacity: LiveMeterPacket.byteCount)
        data.append(LiveMeterPacket.version)
        data.append(signalState.rawValue)
        append(UInt16.zero, to: &data)
        append(level.bitPattern, to: &data)
        append(sequence, to: &data)
        append(Date().timeIntervalSince1970.bitPattern, to: &data)

        try? data.write(to: url, options: .atomic)
    }

    static func clearLiveMeter() {
        guard let url = liveMeterFileURL() else { return }
        try? FileManager.default.removeItem(at: url)
    }
    
    private static var lastHeartbeatUpdateTime: TimeInterval = 0

    private static func ttsRequestURL(fileManager: FileManager) -> URL? {
        guard let containerURL = fileManager.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else {
            return nil
        }

        return containerURL
            .appendingPathComponent("TTS", isDirectory: true)
            .appendingPathComponent("request.json", isDirectory: false)
    }
    
    static func touchHeartbeat() {
        let now = Date().timeIntervalSince1970
        // Limit frequency to ~1Hz to avoid UserDefaults thrashing
        guard now - lastHeartbeatUpdateTime >= 1.0 else { return }
        lastHeartbeatUpdateTime = now
        
        let d = defaults
        d?.set(now, forKey: Key.sessionTimestamp)
        
    }

    static func reportKeyboardOnboardingState(hasFullAccess: Bool) {
        let now = Date().timeIntervalSince1970
        defaults?.set(hasFullAccess, forKey: Key.keyboardOnboardingHasFullAccess)

        if hasFullAccess {
            defaults?.set(now, forKey: Key.keyboardOnboardingAccessTimestamp)
        }
    }

    static func reportKeyboardOnboardingPresentation() {
        defaults?.set(Date().timeIntervalSince1970, forKey: Key.keyboardOnboardingPresentationTimestamp)
    }

    static func clearKeyboardOnboardingPresentation() {
        defaults?.removeObject(forKey: Key.keyboardOnboardingPresentationTimestamp)
    }

    // MARK: - Read (Both)

    static func isAppActive() -> Bool {
        guard let timestamp = defaults?.object(forKey: Key.appActiveTimestamp) as? TimeInterval else {
            return false
        }
        return Date().timeIntervalSince1970 - timestamp < heartbeatFreshnessWindow
    }
    
    static func isSessionWarm() -> Bool {
        guard let d = defaults else { return false }        
        let ts = d.double(forKey: Key.sessionTimestamp)
        guard ts > 0 else { return false }
        
        return Date().timeIntervalSince1970 - ts < heartbeatFreshnessWindow
    }
    
    static func currentRecordingState() -> String? {
        let d = defaults
        
        return d?.string(forKey: Key.recordingState)
    }

    static func sessionHasBluetoothAudioRoute() -> Bool {
        defaults?.object(forKey: Key.sessionHasBluetoothAudioRoute) as? Bool ?? false
    }

    static func currentRecordingStateAge() -> TimeInterval? {
        guard let d = defaults else { return nil }
        let ts = d.double(forKey: Key.recordingStateTimestamp)
        guard ts > 0 else { return nil }
        return Date().timeIntervalSince1970 - ts
    }
    
    /// The latest transcription, kept until a new one replaces it.
    static func latestTranscription() -> String? {
        let d = defaults
        
        return d?.string(forKey: Key.transcription)
    }

    /// The latest transcription when it is the result of the dictation started last, or nil
    /// while that dictation has published none.
    static func currentDictationTranscription() -> String? {
        guard defaults?.bool(forKey: Key.transcriptionIsFromEarlierDictation) != true else {
            return nil
        }
        return latestTranscription()
    }

    static func latestTranscriptionID() -> UUID? {
        guard let rawValue = defaults?.string(forKey: Key.transcriptionID) else {
            return nil
        }

        return UUID(uuidString: rawValue)
    }

    static func latestTranscriptionStyleIdentifier() -> String? {
        defaults?.string(forKey: Key.transcriptionStyleIdentifier)
    }

    static func currentTTSState() -> KeyVoxTTSState {
        guard let rawValue = defaults?.string(forKey: Key.ttsState),
              let state = KeyVoxTTSState(rawValue: rawValue) else {
            return .idle
        }

        return state
    }

    static func currentTTSIsPaused() -> Bool {
        defaults?.object(forKey: Key.ttsIsPaused) as? Bool ?? false
    }

    static func currentTTSPlaybackProgress() -> Double {
        defaults?.object(forKey: Key.ttsPlaybackProgress) as? Double ?? 0
    }

    static func currentTTSStateAge() -> TimeInterval? {
        guard let timestamp = defaults?.object(forKey: Key.ttsStateTimestamp) as? TimeInterval else {
            return nil
        }

        return Date().timeIntervalSince1970 - timestamp
    }

    static func hadRecentTTSPlayback() -> Bool {
        guard let timestamp = defaults?.object(forKey: Key.recentTTSPlaybackTimestamp) as? TimeInterval else {
            return false
        }

        return Date().timeIntervalSince1970 - timestamp < recentTTSWarmStartWindow
    }

    static func currentTTSErrorMessage() -> String? {
        defaults?.string(forKey: Key.ttsErrorMessage)
    }

    static func keyboardOnboardingAccessTimestamp() -> TimeInterval? {
        guard let d = defaults else { return nil }

        let timestamp = d.double(forKey: Key.keyboardOnboardingAccessTimestamp)
        guard timestamp.isFinite, timestamp > 0 else {
            return nil
        }

        return timestamp
    }

    static func keyboardOnboardingPresentationTimestamp() -> TimeInterval? {
        guard let d = defaults else { return nil }

        let timestamp = d.double(forKey: Key.keyboardOnboardingPresentationTimestamp)
        guard timestamp.isFinite, timestamp > 0 else {
            return nil
        }

        return timestamp
    }

    static func keyboardOnboardingHasFullAccess() -> Bool {
        defaults?.object(forKey: Key.keyboardOnboardingHasFullAccess) as? Bool ?? false
    }

    static func currentLiveMeterSnapshot() -> KeyVoxIPCLiveMeterSnapshot? {
        guard let url = liveMeterFileURL(),
              let data = try? Data(contentsOf: url),
              data.count == LiveMeterPacket.byteCount else {
            return nil
        }

        var offset = 0
        guard let version = read(UInt8.self, from: data, at: &offset),
              version == LiveMeterPacket.version,
              let rawSignalState = read(UInt8.self, from: data, at: &offset),
              let signalState = KeyVoxIPCLiveMeterSignalState(rawValue: rawSignalState) else {
            return nil
        }

        offset += MemoryLayout<UInt16>.size

        guard let levelBits = read(UInt32.self, from: data, at: &offset),
              let sequence = read(UInt32.self, from: data, at: &offset),
              let timestampBits = read(UInt64.self, from: data, at: &offset) else {
            return nil
        }

        return KeyVoxIPCLiveMeterSnapshot(
            level: Float(bitPattern: levelBits),
            signalState: signalState,
            sequence: sequence,
            timestamp: Double(bitPattern: timestampBits)
        )
    }

    private static func liveMeterFileURL(fileManager: FileManager = .default) -> URL? {
        fileManager
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
            .appendingPathComponent(LiveMeterPacket.fileName, isDirectory: false)
    }

    private static func append<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
        var littleEndian = value.littleEndian
        withUnsafeBytes(of: &littleEndian) { bytes in
            data.append(contentsOf: bytes)
        }
    }

    private static func read<T: FixedWidthInteger>(_ type: T.Type, from data: Data, at offset: inout Int) -> T? {
        let endOffset = offset + MemoryLayout<T>.size
        guard endOffset <= data.count else { return nil }

        var value: T = 0
        _ = withUnsafeMutableBytes(of: &value) { buffer in
            data.copyBytes(to: buffer, from: offset..<endOffset)
        }
        offset = endOffset
        return T(littleEndian: value)
    }
}
