import Foundation

/// The app's connection to the Speak AU extension's process: starting the extension, exchanging
/// messages with it, and letting go of it. Every call waits for the extension, so callers run it
/// off the main thread, and calls from several threads at once are safe.
nonisolated protocol SpeakAUConnection: AnyObject, Sendable {
    /// Starts the extension if it is not running. Reports whether it is connected.
    func connect() -> Bool
    /// Returns nil when the extension is not connected or its process is gone; a gone process
    /// also drops the connection, so the next `connect` starts the extension again.
    func send(_ command: SpeakAUContract.Command, _ payload: [AnyHashable: Any]) -> [AnyHashable: Any]?
    /// Has the extension free its models and lets go of it.
    func disconnect()
}

nonisolated extension SpeakAUConnection {
    func send(_ command: SpeakAUContract.Command) -> [AnyHashable: Any]? {
        send(command, [:])
    }

    /// Sends a message that a process started just now answers the same as one that has been
    /// running. A connection whose process went away since it was made is only found out by
    /// sending on it, so a send that fails connects again and sends once more.
    func sendStartingExtensionIfNeeded(
        _ command: SpeakAUContract.Command,
        _ payload: [AnyHashable: Any]
    ) -> [AnyHashable: Any]? {
        guard connect() else { return nil }
        if let reply = send(command, payload) { return reply }
        guard connect() else { return nil }
        return send(command, payload)
    }
}
