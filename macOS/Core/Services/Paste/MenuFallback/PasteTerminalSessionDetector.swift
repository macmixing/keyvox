import Cocoa
import Darwin

/// A terminal app takes a paste even when the program in its window has ended and nothing can receive it.
enum PasteTerminalSessionDetector {
    static func isTerminalWithoutSession(processID: pid_t) -> Bool {
        guard let bundleURL = NSRunningApplication(processIdentifier: processID)?.bundleURL,
              let bundle = Bundle(url: bundleURL),
              declaresShellRole(bundle.infoDictionary ?? [:]) else {
            return false
        }
        return !hasDescendantWithTerminal(of: processID, in: runningProcesses())
    }

    static func declaresShellRole(_ info: [String: Any]) -> Bool {
        let documentTypes = info["CFBundleDocumentTypes"] as? [[String: Any]] ?? []
        return documentTypes.contains { $0["CFBundleTypeRole"] as? String == "Shell" }
    }

    struct RunningProcess {
        let processID: pid_t
        let parentID: pid_t
        let hasTerminal: Bool
    }

    static func hasDescendantWithTerminal(of rootID: pid_t, in processes: [RunningProcess]) -> Bool {
        let childrenByParent = Dictionary(grouping: processes, by: \.parentID)
        var pending = [rootID]
        var visited = Set(pending)
        while let processID = pending.popLast() {
            for child in childrenByParent[processID] ?? [] where visited.insert(child.processID).inserted {
                if child.hasTerminal { return true }
                pending.append(child.processID)
            }
        }
        return false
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
                hasTerminal: $0.kp_eproc.e_tdev != -1
            )
        }
    }
}
