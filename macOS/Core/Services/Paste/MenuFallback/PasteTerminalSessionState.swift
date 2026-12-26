/// One look at a terminal session.
struct PasteTerminalSessionState {
    /// Bytes the app has written to the session and read from it so far.
    var bytesHandledByApp: Int64 = 0
    /// When a program in the session last read input and last wrote output, in nanoseconds.
    var lastProgramRead: Int64 = 0
    var lastProgramWrite: Int64 = 0
}
