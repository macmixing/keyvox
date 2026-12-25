import Foundation
import Accelerate
@preconcurrency import llama
typealias SetExact = @convention(c) (Bool) -> Void
let setExact: SetExact? = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "ggml_metal_set_single_row_kernels").map { unsafeBitCast($0, to: SetExact.self) }
func top2(_ p: UnsafePointer<Float>, _ n: Int) -> (Int, Float) {
    var b: Float = 0; var i: vDSP_Length = 0; vDSP_maxvi(p, 1, &b, &i, vDSP_Length(n)); let k = Int(i); var r = -Float.infinity, h: Float = 0
    if k > 0 { vDSP_maxv(p, 1, &h, vDSP_Length(k)); r = max(r, h) }
    if k + 1 < n { vDSP_maxv(p + k + 1, 1, &h, vDSP_Length(n - k - 1)); r = max(r, h) }
    return (k, b - r)
}
extension Raw {
    func prefill(_ t: [llama_token]) { var i = 0; while i < t.count { let e = min(i + 512, t.count); decode(Array(t[i..<e]), at: Int32(i), logitsFrom: e == t.count ? e - i - 1 : e - i); i = e } }
}
func probe(_ raw: Raw, system: String, texts: [String], keepRows: Bool) {
    let nv = Int(llama_vocab_n_tokens(raw.vocab))
    var tokens = 0, seqMs = 0.0, mmMs = 0.0, exMs = 0.0, mmFlips = 0, exFlips = 0, exRowsDifferent = 0, exRows = 0
    var flipMargins: [Float] = [], shift: [Double] = [], small = [Float: Int](), textsSmall = [Float: Int](), crossed = 0, maxShiftRow: Float = 0
    var firstRowSame = 0
    for text in texts {
        let prompt = raw.prompt(system, text); raw.clear(); raw.prefill(prompt)
        var reply: [llama_token] = [], margins: [Float] = [], rows: [[Float]] = []
        let a = now()
        while true {
            let p = llama_get_logits_ith(raw.ctx, -1)!; let (k, m) = top2(p, nv); margins.append(m); if keepRows { rows.append(raw.row(-1)) }
            if llama_vocab_is_eog(raw.vocab, llama_token(k)) || reply.count > 700 { break }
            reply.append(llama_token(k)); raw.decode([llama_token(k)], at: Int32(prompt.count + reply.count - 1), logitsFrom: 0)
        }
        seqMs += now() - a; tokens += reply.count
        if reply.count >= 500 || reply.isEmpty { continue }
        func check(_ exact: Bool) -> [(Int, Float)] {
            raw.forget(Int32(prompt.count)); if exact { setExact!(true) }
            let s = now(); raw.decode(reply, at: Int32(prompt.count), logitsFrom: 0); llama_synchronize(raw.ctx)
            if exact { exMs += now() - s; setExact!(false) } else { mmMs += now() - s }
            return reply.indices.map { i in
                let p = llama_get_logits_ith(raw.ctx, Int32(i))!
                if keepRows { var d: Float = 0; for j in 0..<nv { d = max(d, abs(p[j] - rows[i + 1][j])) }; if exact { exRows += 1; if d != 0 { exRowsDifferent += 1 } } else { maxShiftRow = max(maxShiftRow, d) } }
                return top2(p, nv) }
        }
        let want = reply.dropFirst().map(Int.init)
        let mm = check(false)
        var smallest = Float.infinity
        for i in mm.indices { let ok = i < want.count ? mm[i].0 == want[i] : llama_vocab_is_eog(raw.vocab, llama_token(mm[i].0))
            if !ok { mmFlips += 1; flipMargins.append(mm[i].1) } else { shift.append(Double(abs(mm[i].1 - margins[i + 1]))) }
            smallest = min(smallest, mm[i].1)
            for t: Float in [0.05, 0.1, 0.2, 0.3, 0.5, 0.75, 1] where mm[i].1 < t { small[t, default: 0] += 1 } }
        for t: Float in [0.05, 0.1, 0.2, 0.3, 0.5, 0.75, 1] where smallest < t { textsSmall[t, default: 0] += 1 }
        if setExact != nil { for (i, r) in check(true).enumerated() { let ok = i < want.count ? r.0 == want[i] : llama_vocab_is_eog(raw.vocab, llama_token(r.0)); if !ok { exFlips += 1 } } }
    }
    _ = crossed; _ = firstRowSame
    print("texts \(texts.count) reply tokens \(tokens)  one at a time \(f(seqMs / Double(texts.count))) ms/text  one pass \(f(mmMs / Double(texts.count))) ms/text  exact pass \(f(exMs / Double(texts.count))) ms/text")
    print("one pass: flips \(mmFlips) margins at flips \(flipMargins.sorted().suffix(12))  margin shift p50 \(f(pct(shift, 0.5), 3)) p99 \(f(pct(shift, 0.99), 3)) p99.9 \(f(pct(shift, 0.999), 3)) max \(f(shift.max()!, 3))")
    print("below threshold, tokens %:", small.sorted { $0.key < $1.key }.map { "\($0.key): \(f(100 * Double($0.value) / Double(tokens), 2))" }, " texts %:", textsSmall.sorted { $0.key < $1.key }.map { "\($0.key): \(f(100 * Double($0.value) / Double(texts.count)))" })
    if setExact != nil { print("exact pass: flips \(exFlips), rows not bit-identical \(exRowsDifferent) of \(exRows); largest score change one pass \(maxShiftRow)") }
}
