import Cocoa
import Darwin

/// Finds the sessions a terminal app has open and reads how much passes through them.
struct PasteTerminalSessionReader: PasteTerminalSessionReading {
    struct RunningProcess {
        let processID: pid_t
        let parentID: pid_t
        let terminal: dev_t
    }

    private struct OpenFile {
        let processID: pid_t
        let descriptor: Int32
    }

    private struct Session {
        /// Any further copies the app holds share the position of this one.
        let appFile: OpenFile
        let devicePath: String?
    }

    private let sessions: [UInt32: Session]

    /// Fails for apps that are not terminals.
    init?(processID: pid_t) {
        guard let bundleURL = NSRunningApplication(processIdentifier: processID)?.bundleURL,
              Self.declaresShellRole(Bundle(url: bundleURL)?.infoDictionary ?? [:]) else { return nil }
        sessions = Self.openSessions(
            processID: processID,
            bundlePath: bundleURL.resolvingSymlinksInPath().path + "/"
        )
    }

    static func declaresShellRole(_ info: [String: Any]) -> Bool {
        let documentTypes = info["CFBundleDocumentTypes"] as? [[String: Any]] ?? []
        return documentTypes.contains { $0["CFBundleTypeRole"] as? String == "Shell" }
    }

    func sessionStates() -> [UInt32: PasteTerminalSessionState] {
        sessions.compactMapValues { session in
            guard let offset = Self.deviceFile(session.appFile)?.offset else { return nil }
            var state = PasteTerminalSessionState(bytesHandledByApp: offset)
            var status = stat()
            if let path = session.devicePath, stat(path, &status) == 0 {
                state.lastProgramRead = Self.nanoseconds(status.st_atimespec)
                state.lastProgramWrite = Self.nanoseconds(status.st_mtimespec)
            }
            return state
        }
    }

    func bytesHandledByApp() -> [UInt32: Int64] {
        sessions.compactMapValues { Self.deviceFile($0.appFile)?.offset }
    }

    private static func openSessions(processID: pid_t, bundlePath: String) -> [UInt32: Session] {
        var multiplexer = stat()
        guard stat("/dev/ptmx", &multiplexer) == 0 else { return [:] }
        let processes = runningProcesses()
        // Sessions can belong to a helper: one the app started, or one from its bundle that outlives it.
        let helpers = processes.map(\.processID).filter { executablePath(of: $0).hasPrefix(bundlePath) }

        var sessions: [UInt32: Session] = [:]
        for appProcess in descendants(of: Set(helpers + [processID]), in: processes) {
            for file in openFiles(of: appProcess) {
                guard let device = deviceFile(file)?.device, major(device) == major(multiplexer.st_rdev),
                      sessions[minor(device)] == nil else { continue }
                let terminal = processes.first { $0.terminal != -1 && minor($0.terminal) == minor(device) }?.terminal
                let name = terminal.flatMap { devname($0, S_IFCHR) }.map { String(cString: $0) }
                sessions[minor(device)] = Session(appFile: file, devicePath: name.map { "/dev/" + $0 })
            }
        }
        return sessions
    }

    static func descendants(of roots: Set<pid_t>, in processes: [RunningProcess]) -> Set<pid_t> {
        let childrenByParent = Dictionary(grouping: processes, by: \.parentID)
        var pending = Array(roots)
        var visited = roots
        while let processID = pending.popLast() {
            for child in childrenByParent[processID] ?? [] where visited.insert(child.processID).inserted {
                pending.append(child.processID)
            }
        }
        return visited
    }

    private static func runningProcesses() -> [RunningProcess] {
        var query = [CTL_KERN, KERN_PROC, KERN_PROC_ALL]
        var size = 0
        guard sysctl(&query, UInt32(query.count), nil, &size, nil, 0) == 0 else { return [] }

        let stride = MemoryLayout<kinfo_proc>.stride
        var processes = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 64)
        size = processes.count * stride
        guard sysctl(&query, UInt32(query.count), &processes, &size, nil, 0) == 0 else { return [] }

        return processes.prefix(size / stride).map {
            RunningProcess(
                processID: $0.kp_proc.p_pid,
                parentID: $0.kp_eproc.e_ppid,
                terminal: $0.kp_eproc.e_tdev
            )
        }
    }

    private static func openFiles(of processID: pid_t) -> [OpenFile] {
        let stride = MemoryLayout<proc_fdinfo>.stride
        let size = proc_pidinfo(processID, PROC_PIDLISTFDS, 0, nil, 0)
        guard size > 0 else { return [] }
        var files = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(size) / stride + 16)
        let filledSize = proc_pidinfo(processID, PROC_PIDLISTFDS, 0, &files, Int32(files.count * stride))
        guard filledSize > 0 else { return [] }
        return files.prefix(Int(filledSize) / stride)
            .filter { $0.proc_fdtype == UInt32(PROX_FDTYPE_VNODE) }
            .map { .init(processID: processID, descriptor: $0.proc_fd) }
    }

    private static func deviceFile(_ file: OpenFile) -> (device: dev_t, offset: Int64)? {
        var info = vnode_fdinfo()
        let size = Int32(MemoryLayout<vnode_fdinfo>.size)
        guard proc_pidfdinfo(file.processID, file.descriptor, PROC_PIDFDVNODEINFO, &info, size) == size,
              info.pvi.vi_stat.vst_mode & S_IFMT == S_IFCHR else { return nil }
        return (dev_t(bitPattern: info.pvi.vi_stat.vst_rdev), info.pfi.fi_offset)
    }

    private static func executablePath(of processID: pid_t) -> String {
        var path = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(processID, &path, UInt32(path.count)) > 0 else { return "" }
        return String(cString: path)
    }

    private static func nanoseconds(_ time: timespec) -> Int64 {
        Int64(time.tv_sec) * 1_000_000_000 + Int64(time.tv_nsec)
    }

    private static func major(_ device: dev_t) -> Int32 { (device >> 24) & 0xff }
    private static func minor(_ device: dev_t) -> UInt32 { UInt32(bitPattern: device) & 0xff_ffff }
}
