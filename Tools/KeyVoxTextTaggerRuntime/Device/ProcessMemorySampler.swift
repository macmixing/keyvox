import Darwin
import Foundation
import os

/// Samples this process's physical footprint and the memory left before its limit, from a
/// background thread, between `start()` and `stop()`.
final class ProcessMemorySampler: @unchecked Sendable {
    struct Reading {
        let peakFootprint: UInt64
        let leastAvailable: Int
    }

    private let lock = NSLock()
    private var running = false
    private var peakFootprint: UInt64 = 0
    private var leastAvailable = Int.max

    func start() {
        lock.withLock { running = true }
        Thread.detachNewThread { [self] in
            while lock.withLock({ running }) {
                let footprint = Self.footprint(), available = os_proc_available_memory()
                lock.withLock {
                    peakFootprint = max(peakFootprint, footprint)
                    leastAvailable = min(leastAvailable, available)
                }
                usleep(10_000)
            }
        }
    }

    func stop() -> Reading {
        lock.withLock {
            running = false
            return Reading(peakFootprint: max(peakFootprint, Self.footprint()), leastAvailable: leastAvailable)
        }
    }

    static func footprint() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return status == KERN_SUCCESS ? info.phys_footprint : 0
    }
}
