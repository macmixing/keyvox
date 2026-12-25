import Foundation
import KeyVoxStyleRewrite
import AppDev
import AppPR
import AppNew
import LINew
@preconcurrency import llama
struct Phase { var total = 0.0, load = 0.0, prompt = 0.0, writing = 0.0, generate = 0.0, release = 0.0, gpu = 0.0, commits = 0.0, tokens = 0.0, applied = true }
@MainActor func timeline(style: StyleRewriteStyle, sets: [(String, [String])], rounds: Int, which: [String], prewarm: Bool, prefix: Bool) async {
    GPUClock.shared.install()
    let m = URL(fileURLWithPath: modelPath)
    let apps: [String: (any DictationTextTransforming, () async -> Void)] = ["dev": makeDev(modelURL: m), "pr": makePR(modelURL: m), "new": makeNew(modelURL: m)]
    func once(_ w: String, _ text: String) async -> Phase {
        let (t, release) = apps[w]!; var p = Phase()
        if prewarm { t.prewarm(request: StyleRewriteDictationConfiguration.request(for: style, baseText: "")!); try? await Task.sleep(nanoseconds: 700_000_000) } // "recording"
        _ = GPUClock.shared.take(); _ = takeDev(); _ = takePR(); _ = takeNew()
        let a = now(); let r = await t.transform(StyleRewriteDictationConfiguration.request(for: style, baseText: text)!); let b = now()
        let g = GPUClock.shared.take(); let c = now(); await release(); let d = now()
        let x = (w == "dev" ? takeDev() : w == "pr" ? takePR() : takeNew()).map { $0 * 1000 }
        p.total = b - a; p.load = x[0]; p.prompt = x[1]; p.writing = x[2]; p.generate = x[3]; p.release = d - c; p.gpu = g.ms; p.commits = Double(g.commits); p.tokens = x[4] / 1000; p.applied = r.errors.isEmpty
        return p
    }
    for w in which { _ = await once(w, sets[0].1[0]) }
    print("\(style.rawValue) prewarm=\(prewarm) prefix=\(prefix)  medians, ms\nset     writer  total | load prompt writing repairs+other | release(after) | GPU busy commits tokens")
    for (name, texts) in sets {
        var all: [String: [Phase]] = [:]
        for r in 0..<rounds { for t in texts { for w in (r % 2 == 0 ? which : which.reversed()) { all[w, default: []].append(await once(w, t)) } } }
        for w in which { let q = all[w]!; func md(_ k: (Phase) -> Double) -> Double { median(q.map(k)) }
            print(String(format: "%-7@ %-5@ %7.1f | %5.0f %6.1f %7.1f %6.1f | %5.1f | %7.1f %4.0f %4.0f %@", name as NSString, w as NSString, md { $0.total }, md { $0.load }, md { $0.prompt }, md { $0.writing }, md { $0.total - $0.generate }, md { $0.release }, md { $0.gpu }, md { $0.commits }, md { $0.tokens }, q.allSatisfy(\.applied) ? "" : "(some fell back)")) }
    }
}
/// First use in a fresh process: every stage by itself.
@MainActor func cold(_ which: String) async {
    let a = now(); let m = URL(fileURLWithPath: modelPath)
    let (t, release) = which == "dev" ? makeDev(modelURL: m) : makeNew(modelURL: m)
    t.prewarm(request: StyleRewriteDictationConfiguration.request(for: .polished, baseText: "")!)
    try? await Task.sleep(nanoseconds: 1_000_000); var line = ""
    for i in 0..<3 { _ = takeDev(); _ = takeNew(); let b = now(); _ = await t.transform(StyleRewriteDictationConfiguration.request(for: .polished, baseText: sample)!); let x = which == "dev" ? takeDev() : takeNew()
        line += " run\(i + 1) \(f(now() - b)) (load \(f(x[0] * 1000)) prompt \(f(x[1] * 1000)) writing \(f(x[2] * 1000)))" }
    print("cold \(which):\(line) total since start \(f(now() - a))"); await release()
}

/// A new user's first rewrite: 3 s of speaking, then the wait. `warm` compiles the shaders `lead` ms before speaking starts, without the model.
@MainActor func firstUse(warm: Bool, lead: Double) async {
    let m = URL(fileURLWithPath: modelPath), (t, release) = makeDev(modelURL: m)
    if warm { DispatchQueue.global(qos: .utility).async { ggml_backend_load_all(); if let d = ggml_backend_dev_by_type(GGML_BACKEND_DEVICE_TYPE_GPU), let b = ggml_backend_dev_init(d, nil) { ggml_backend_free(b) } } }
    try? await Task.sleep(nanoseconds: UInt64(lead * 1e6)); let idle = footprintMB()
    t.prewarm(request: StyleRewriteDictationConfiguration.request(for: .polished, baseText: "")!); try? await Task.sleep(nanoseconds: 3_000_000_000)
    let b = now(); let r = await t.transform(StyleRewriteDictationConfiguration.request(for: .polished, baseText: sample)!)
    print("first use warm=\(warm) lead=\(Int(lead)) ms: waits \(f(now() - b)) ms after speaking, memory before speaking \(f(idle)) MB, errors \(r.errors.count)"); await release()
}
