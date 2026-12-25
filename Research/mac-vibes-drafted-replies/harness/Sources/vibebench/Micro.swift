import Foundation
@preconcurrency import llama
func micro(_ raw: Raw, sizes: [Int], rounds: Int, system: String, text: String) {
    let base = raw.prompt(system, text); let src = raw.tokens(text, special: false)
    let filler = (0..<600).map { src[$0 % src.count] }
    raw.clear(); raw.decode(base, at: 0, logitsFrom: base.count - 1); llama_synchronize(raw.ctx)
    let p = Int32(base.count)
    var wall: [String: [Double]] = [:], gpu: [String: [Double]] = [:], enc: [String: [Double]] = [:]
    _ = GPUClock.shared.take()
    for r in 0..<(rounds + 2) { for n in sizes.shuffled() { for all in [true, false] {
        let key = "\(n)-\(all)"
        // the same shape twice so that graph reuse matches the steady state of a token loop
        for k in 0..<2 {
            raw.forget(p); llama_synchronize(raw.ctx); _ = GPUClock.shared.take()
            let a = now(); raw.decode(Array(filler[0..<n]), at: p, logitsFrom: all ? 0 : n - 1); let b = now()
            llama_synchronize(raw.ctx); let c = now()
            if r >= 2 && k == 1 { wall[key, default: []].append(c - a); enc[key, default: []].append(b - a); gpu[key, default: []].append(GPUClock.shared.take().ms) }
        } } } }
    print("prefix \(base.count) tokens; ms median of \(rounds)\n  n | all-logits wall / call / GPU | last-logits wall / call / GPU")
    for n in sizes { let t = "\(n)-true", l = "\(n)-false"
        print(String(format: "%4d | %6.2f %6.2f %6.2f | %6.2f %6.2f %6.2f", n, median(wall[t]!), median(enc[t]!), median(gpu[t]!), median(wall[l]!), median(enc[l]!), median(gpu[l]!))) }
}
