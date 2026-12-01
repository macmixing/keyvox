import Foundation

/// TEMPORARY benchmark hook: receives the runtime's timing lines so a host can write them where
/// it can read them back.
public enum KeyVoxTTSDiagnostics {
    nonisolated(unsafe) public static var logHandler: (@Sendable (String) -> Void)?
}
