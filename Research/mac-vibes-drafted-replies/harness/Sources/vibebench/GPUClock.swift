import Foundation
import Metal
import ObjectiveC
/// Adds up the time command buffers really ran on the GPU, by hooking -commit.
final class GPUClock: @unchecked Sendable {
    static let shared = GPUClock()
    private let lock = NSLock()
    private var spans: [(Double, Double)] = []
    private(set) var commits = 0
    private var pending = 0
    func install() {
        let device = MTLCreateSystemDefaultDevice()!
        let buffer = device.makeCommandQueue()!.makeCommandBuffer()!
        let sel = NSSelectorFromString("commit")
        guard let method = class_getInstanceMethod(type(of: buffer), sel) else { print("no commit"); return }
        typealias Fn = @convention(c) (AnyObject, Selector) -> Void
        let original = unsafeBitCast(method_getImplementation(method), to: Fn.self)
        let block: @convention(block) (AnyObject) -> Void = { obj in
            let cb = obj as! MTLCommandBuffer
            self.lock.lock(); self.commits += 1; self.pending += 1; self.lock.unlock()
            cb.addCompletedHandler { done in
                self.lock.lock(); self.spans.append((done.gpuStartTime, done.gpuEndTime)); self.pending -= 1; self.lock.unlock()
            }
            original(obj, sel)
        }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }
    /// Union of the spans in ms and number of commits since the last call.
    func take() -> (ms: Double, commits: Int) {
        while true { lock.lock(); let p = pending; lock.unlock(); if p == 0 { break }; usleep(50) }
        lock.lock(); defer { lock.unlock() }
        var total = 0.0, end = 0.0
        for s in spans.sorted(by: { $0.0 < $1.0 }) { let a = max(s.0, end); if s.1 > a { total += s.1 - a; end = s.1 } }
        let c = commits; spans = []; commits = 0
        return (total * 1000, c)
    }
}
func now() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e6 }
func median(_ x: [Double]) -> Double { let s = x.sorted(); return s.isEmpty ? .nan : (s.count % 2 == 1 ? s[s.count/2] : (s[s.count/2-1] + s[s.count/2]) / 2) }
func pct(_ x: [Double], _ p: Double) -> Double { let s = x.sorted(); return s[min(s.count-1, Int(Double(s.count) * p))] }
func f(_ x: Double, _ d: Int = 1) -> String { String(format: "%.\(d)f", x) }
