import Foundation

protocol PasteTerminalSessionReading {
    func sessionStates() -> [UInt32: PasteTerminalSessionState]
    func bytesHandledByApp() -> [UInt32: Int64]
}

/// Watches during a paste whether a terminal app passes the text on to one of its sessions.
/// A tab whose program has ended still takes a paste, but nothing receives it.
final class PasteTerminalInputMonitor {
    /// Long text is passed on in pieces.
    private static let longestExpectedPiece = 256
    /// Marks that programs can ask a terminal to put around pasted text.
    private static let pasteMarksByteCount: Int64 = 12
    /// Short enough to see the text being written apart from the output that is read around it.
    private static let samplingInterval: useconds_t = 100

    private let reader: PasteTerminalSessionReading
    private let byteCount: Int64
    private let initialStates: [UInt32: PasteTerminalSessionState]
    private let lock = NSLock()
    private var sessionsSentTheText: Set<UInt32> = []
    private var isFinished = false

    init(text: String, reader: PasteTerminalSessionReading) {
        byteCount = Int64(text.utf8.count)
        self.reader = reader
        initialStates = reader.sessionStates()
    }

    func start() {
        Thread { [self] in
            var earlier = initialStates.mapValues(\.bytesHandledByApp)
            while !lock.withLock({ isFinished }) {
                usleep(Self.samplingInterval)
                let current = reader.bytesHandledByApp()
                noteBytesHandledByApp(from: earlier, to: current)
                earlier = current
            }
        }.start()
    }

    func finish() {
        lock.withLock { isFinished = true }
    }

    func noteBytesHandledByApp(from earlier: [UInt32: Int64], to current: [UInt32: Int64]) {
        // The text on its own, with its marks, or together with its echo.
        let sizes = [byteCount, byteCount + Self.pasteMarksByteCount, 2 * byteCount]
        for (session, bytes) in current {
            guard let earlierBytes = earlier[session], sizes.contains(bytes - earlierBytes) else { continue }
            lock.withLock { _ = sessionsSentTheText.insert(session) }
        }
    }

    func didSessionReceiveText() -> Bool {
        reader.sessionStates().contains { session, current in
            guard let initial = initialStates[session],
                  current.bytesHandledByApp - initial.bytesHandledByApp
                    >= min(byteCount, Int64(Self.longestExpectedPiece)) else { return false }
            // The app also reads the output of a busy program, so only a session without output, or one
            // whose program read input, shows by the amount alone that the app sent the text.
            return current.lastProgramRead != initial.lastProgramRead
                || current.lastProgramWrite == initial.lastProgramWrite
                || lock.withLock { sessionsSentTheText.contains(session) }
        }
    }
}
