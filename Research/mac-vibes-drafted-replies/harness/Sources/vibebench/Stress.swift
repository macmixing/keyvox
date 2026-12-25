import Foundation
import Metal
import LINew
func footprintMB() -> Double {
    var info = task_vm_info_data_t(); var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
    return Double(info.phys_footprint) / 1048576
}
func peakMB() -> Double {
    var info = task_vm_info_data_t(); var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
    return Double(info.ledger_phys_footprint_peak) / 1048576
}
@MainActor func limits(style: String, texts: [String], which: String) async {
    let e = Engines(style: style); var rng = SystemRandomNumberGenerator(); var bad = 0, n = 0, truncated = 0
    for t in texts { let full = Engines.limit(t); for l in [1, 2, Int.random(in: 3...max(4, full / 3), using: &rng), Int.random(in: full / 3...full, using: &rng), full - 16, full - 14] where l > 0 {
        let a = await e.run("dev", t, limit: l).0, b = await e.run(which, t, limit: l).0; n += 1; if a.hasPrefix("ERR") { truncated += 1 }
        if a != b { bad += 1; print("LIMIT \(l)\n  \(a)\n  \(b)") } } }
    print("LIMITS \(style) \(which): \(bad) of \(n) differ, \(truncated) hit the limit")
}
@MainActor func cancels(style: String, texts: [String], which: String, rounds: Int) async {
    let e = Engines(style: style); let ref = try! JSONDecoder().decode([String: String].self, from: Data(contentsOf: URL(fileURLWithPath: "/private/tmp/keyvox-vibes10x/mac/ref-\(style)-identity.json")))
    var stop: [Double] = [], bad = 0, cancelled = 0
    for r in 0..<rounds { let i = Int.random(in: 0..<texts.count), t = texts[(0..<8).map { _ in Int.random(in: 0..<texts.count) }.max { texts[$0].count < texts[$1].count }!]
        let task = Task { await e.run(which, t) }; try? await Task.sleep(nanoseconds: UInt64.random(in: 1_000_000...180_000_000)); let a = now(); task.cancel(); let (s, _) = await task.value
        if s.contains("cancelled") { stop.append(now() - a); cancelled += 1 }
        if let want = ref["\(i)"] { let got = await e.run(which, texts[i]).0; if got != want { bad += 1 } } ; _ = r }
    print("CANCEL \(style) \(which): \(cancelled) of \(rounds) cancelled, stop median \(f(median(stop))) worst \(f(stop.max() ?? 0)) ms; next rewrite wrong \(bad)")
}
/// Keeps the GPU busy with its own work, about 8 ms per command buffer.
func burn(seconds: Double) {
    let d = MTLCreateSystemDefaultDevice()!, q = d.makeCommandQueue()!
    let lib = try! d.makeLibrary(source: "#include <metal_stdlib>\nusing namespace metal; kernel void k(device float *o [[buffer(0)]], uint i [[thread_position_in_grid]]) { float x = i; for (int j = 0; j < 6000; j++) x = sin(x) + 1.1; o[i] = x; }", options: nil)
    let p = try! d.makeComputePipelineState(function: lib.makeFunction(name: "k")!), b = d.makeBuffer(length: 4 << 20)!
    let end = now() + seconds * 1000; var spans: [Double] = []
    while now() < end { let c = q.makeCommandBuffer()!, e = c.makeComputeCommandEncoder()!; e.setComputePipelineState(p); e.setBuffer(b, offset: 0, index: 0); e.dispatchThreads(MTLSize(width: 1 << 20, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: 256, height: 1, depth: 1)); e.endEncoding(); c.commit(); c.waitUntilCompleted(); spans.append((c.gpuEndTime - c.gpuStartTime) * 1000) }
    print("burn: \(spans.count) buffers, \(f(median(spans))) ms each")
}
@MainActor func memory(_ which: String, _ texts: [String]) async {
    let e = Engines(style: "polished"); let a = footprintMB(); for t in texts { _ = await e.run(which, t) }; print("MEMORY \(which): start \(f(a)) after \(f(footprintMB())) peak \(f(peakMB())) MB")
}
