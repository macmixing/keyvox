import Foundation
import KeyVoxTTS
import Testing
@testable import KeyVox_iOS

struct SpeakAUPocketTTSRuntimeTests {
    @Test func preparesOnANewProcessWhenTheConnectedOneIsGone() async throws {
        let connection = ScriptedConnection()
        connection.connectedProcessIsGone = true
        let runtime = makeRuntime(connection)

        try await runtime.prepareIfNeeded()

        #expect(connection.startedProcessCount == 2)
        #expect(connection.answeredCommands == [.prepare])
    }

    @Test func preparesOnANewProcessWhenTheConnectedOneGoesAwayWhilePreparing() async throws {
        let connection = ScriptedConnection()
        connection.processEndsAfterAnsweringPreparing = true
        let runtime = makeRuntime(connection)

        try await runtime.prepareIfNeeded()

        #expect(connection.startedProcessCount == 2)
        #expect(connection.answeredCommands == [.prepare, .prepare])
    }

    @Test func startsARequestOnANewProcessWhenTheConnectedOneIsGone() async throws {
        let connection = ScriptedConnection()
        connection.connectedProcessIsGone = true
        let runtime = makeRuntime(connection)

        let stream = try await runtime.synthesizeStreaming(
            text: "text",
            voice: .alba,
            startingChunkIndex: 0,
            onBackgroundSpeedLost: { .foreground }
        )
        for try await _ in stream {}

        #expect(connection.startedProcessCount == 2)
        #expect(connection.answeredCommands == [.synthesize, .poll])
    }

    @Test func isUnavailableWhenANewProcessCannotBeStarted() async {
        let connection = ScriptedConnection()
        connection.connectedProcessIsGone = true
        connection.canStartAnotherProcess = false
        let runtime = makeRuntime(connection)

        await #expect(throws: SpeakAUError.unavailable) {
            try await runtime.prepareIfNeeded()
        }
        #expect(connection.answeredCommands.isEmpty)
    }

    @Test func aRequestCutOffPartwayIsNotStartedAgain() async throws {
        let connection = ScriptedConnection()
        connection.processEndsBeforePoll = true
        let runtime = makeRuntime(connection)

        let stream = try await runtime.synthesizeStreaming(
            text: "text",
            voice: .alba,
            startingChunkIndex: 0,
            onBackgroundSpeedLost: { .foreground }
        )

        await #expect(throws: SpeakAUError.unavailable) {
            for try await _ in stream {}
        }
        #expect(connection.answeredCommands == [.synthesize])
    }

    private func makeRuntime(_ connection: ScriptedConnection) -> SpeakAUPocketTTSRuntime {
        SpeakAUPocketTTSRuntime(
            assetLayout: KeyVoxTTSAssetLayout(
                rootDirectoryURL: URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            ),
            client: connection
        )
    }
}

/// Stands in for the extension: a process answers every message until it is gone, and a gone
/// process is only found out by sending to it, which drops the connection.
private final class ScriptedConnection: SpeakAUConnection, @unchecked Sendable {
    private typealias Key = SpeakAUContract.Key

    private let lock = NSLock()
    private var isConnected = true
    private var _connectedProcessIsGone = false
    private var _canStartAnotherProcess = true
    private var _processEndsBeforePoll = false
    private var _processEndsAfterAnsweringPreparing = false
    private var _startedProcessCount = 1
    private var _answeredCommands: [SpeakAUContract.Command] = []

    var connectedProcessIsGone: Bool {
        get { locked { _connectedProcessIsGone } }
        set { locked { _connectedProcessIsGone = newValue } }
    }

    var canStartAnotherProcess: Bool {
        get { locked { _canStartAnotherProcess } }
        set { locked { _canStartAnotherProcess = newValue } }
    }

    var processEndsBeforePoll: Bool {
        get { locked { _processEndsBeforePoll } }
        set { locked { _processEndsBeforePoll = newValue } }
    }

    /// The first process answers its first preparation as still preparing, then goes away.
    var processEndsAfterAnsweringPreparing: Bool {
        get { locked { _processEndsAfterAnsweringPreparing } }
        set { locked { _processEndsAfterAnsweringPreparing = newValue } }
    }

    var startedProcessCount: Int { locked { _startedProcessCount } }
    var answeredCommands: [SpeakAUContract.Command] { locked { _answeredCommands } }

    func connect() -> Bool {
        locked {
            if isConnected { return true }
            guard _canStartAnotherProcess else { return false }
            isConnected = true
            _connectedProcessIsGone = false
            _startedProcessCount += 1
            return true
        }
    }

    func send(_ command: SpeakAUContract.Command, _ payload: [AnyHashable: Any]) -> [AnyHashable: Any]? {
        locked {
            guard isConnected else { return nil }
            if _processEndsBeforePoll, command == .poll {
                _connectedProcessIsGone = true
            }
            guard _connectedProcessIsGone == false else {
                isConnected = false
                return nil
            }
            _answeredCommands.append(command)
            switch command {
            case .prepare:
                if _processEndsAfterAnsweringPreparing {
                    _processEndsAfterAnsweringPreparing = false
                    _connectedProcessIsGone = true
                    return [Key.preparationState: SpeakAUContract.PreparationState.preparing.rawValue]
                }
                return [Key.preparationState: SpeakAUContract.PreparationState.ready.rawValue]
            case .synthesize, .cancel, .unload:
                return [Key.accepted: true]
            case .poll:
                return [Key.frames: [[String: Any]](), Key.isDone: true]
            }
        }
    }

    func disconnect() {
        locked { isConnected = false }
    }

    private func locked<Value>(_ body: () -> Value) -> Value {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}
