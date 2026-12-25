import Foundation
import KeyVoxStyleRewrite
import LIDev
import LIPR
import LINew
import LIExp
struct Out: Equatable { var text: String }
/// The three engines wrappers behind one call. `limit` as in the app: ceil(characters / 4) + 16.
@MainActor final class Engines {
    static var cpu: Bool { CommandLine.arguments.contains("--cpu") }
    let dev: LIDev.LlamaLocalLanguageModel, pr: LIPR.LlamaLocalLanguageModel, new: LINew.LlamaLocalLanguageModel, exp: LIExp.LlamaLocalLanguageModel; let system: String; var lead: Float = 0.3
    init(style: String) {
        let m = URL(fileURLWithPath: modelPath), a = URL(fileURLWithPath: style == "polished" ? polished : casual)
        system = style == "polished" ? StyleRewriteDictationConfiguration.polishedLoRASystemPrompt : StyleRewriteDictationConfiguration.casualLoRASystemPrompt
        dev = .init(modelURL: m, adapterURL: a, gpuOffloadMode: Engines.cpu ? .disabled : .automatic); pr = .init(modelURL: m, adapterURL: a, gpuOffloadMode: Engines.cpu ? .disabled : .automatic); new = .init(modelURL: m, adapterURL: a, gpuOffloadMode: Engines.cpu ? .disabled : .automatic); exp = .init(modelURL: m, adapterURL: a, gpuOffloadMode: Engines.cpu ? .disabled : .automatic)
    }
    static func limit(_ t: String) -> Int { max(1, min(8192, Int(ceil(Double(max(1, Int(ceil(Double(t.count) / 4)))))) + 16)) }
    func run(_ which: String, _ text: String, limit: Int? = nil) async -> (String, Double) {
        let l = limit ?? Self.limit(text); var s: String
        if which.hasPrefix("exp") { // exp[p][width], p = fixed prompt read ahead
            let width = Int(which.filter(\.isNumber)) ?? 64; tuneDrafting(widest: width, lead: lead)
            LIExp.LlamaLocalLanguageModel.systemPromptToPrepare = which.hasPrefix("expp") ? system : nil
            _ = try? await exp.prepare(configuration: .init(contextTokenLimit: 32768))
        }
        let a = now()
        switch which {
        case "dev": do { s = try await dev.generate(.init(systemPrompt: system, userPrompt: text, maximumTokenCount: l, addsSpecialTokens: false), configuration: .init(contextTokenLimit: 32768)).text } catch { s = "ERR \(error)" }
        case "pr": do { s = try await pr.generate(.init(systemPrompt: system, userPrompt: text, maximumTokenCount: l, addsSpecialTokens: false), configuration: .init(contextTokenLimit: 32768)).text } catch { s = "ERR \(error)" }
        case let w where w.hasPrefix("exp"): do { s = try await exp.generate(.init(systemPrompt: system, userPrompt: text, maximumTokenCount: l, addsSpecialTokens: false), configuration: .init(contextTokenLimit: 32768)).text } catch { s = "ERR \(error)" }
        default: do { s = try await new.generate(.init(systemPrompt: system, userPrompt: text, maximumTokenCount: l, addsSpecialTokens: false), configuration: .init(contextTokenLimit: 32768)).text } catch { s = "ERR \(error)" }
        }
        return (s, now() - a)
    }
    /// The state after recording: loaded, and for ours the fixed prompt read when `prefix`.
    func prepare(prefix: Bool) async {
        LIExp.LlamaLocalLanguageModel.systemPromptToPrepare = prefix ? system : nil
        _ = try? await dev.prepare(configuration: .init(contextTokenLimit: 32768)); _ = try? await pr.prepare(configuration: .init(contextTokenLimit: 32768)); _ = try? await new.prepare(configuration: .init(contextTokenLimit: 32768))
    }
}
/// Medians over interleaved rounds. Reports mismatches against develop.
@MainActor func compare(style: String, set: String, texts: [String], rounds: Int, which: [String], prefix: Bool) async {
    let e = Engines(style: style); await e.prepare(prefix: prefix)
    for w in which { for t in texts.prefix(2) { _ = await e.run(w, t) } }
    var times: [String: [[Double]]] = [:]; var mismatch: [String: Int] = [:], errors = 0
    LIExp.LlamaLocalLanguageModel.stats = (0, 0, 0, 0); DraftClock.on = CommandLine.arguments.contains("--clock")
    for r in 0..<rounds { for (i, t) in texts.enumerated() {
        var ref: String?
        for w in (r % 2 == 0 ? which : which.reversed()) {
            let (s, ms) = await e.run(w, t); times[w, default: []].append([Double(i), ms])
            if let ref { if ref != s { mismatch[w, default: 0] += 1; if mismatch[w]! <= 3 { print("MISMATCH \(w)\n  a: \(ref)\n  b: \(s)") } } } else { ref = s }
            if r == 0 && w == which[0] && s.hasPrefix("ERR") { errors += 1 }
        } } }
    if DraftClock.on { for (lo, hi) in [(1, 1), (2, 8), (9, 32), (33, 64), (65, 100), (101, 150), (151, 250), (251, 600)] { let q = DraftClock.rows.filter { $0.n >= lo && $0.n <= hi }; if !q.isEmpty {
        print(String(format: "   pass %3d-%3d tokens x%4d: call %.2f wait %.2f scan %.2f ms", lo, hi, q.count, median(q.map(\.call)), median(q.map(\.wait)), median(q.map(\.scan)))) } } }
    let per = which.map { w in texts.indices.map { i in median(times[w]!.filter { Int($0[0]) == i }.map { $0[1] }) } }
    for (w, p) in zip(which, per).dropFirst() { let q = zip(per[0], p).map { $1 / $0 }; print("   \(w) / \(which[0]) paired: median \(f(median(q), 2)) worst \(f(q.max()!, 2)) slower texts \(q.filter { $0 > 1.03 }.count)") }
    let st = LIExp.LlamaLocalLanguageModel.stats, runs = Double(texts.count * rounds)
    print("\(style) \(set) n=\(texts.count) rounds=\(rounds) errors=\(errors) | " + zip(which, per).map { "\($0): median \(f(median($1))) mean \(f($1.reduce(0, +) / Double($1.count))) p90 \(f(pct($1, 0.9)))" }.joined(separator: " | ") + " | mismatches \(mismatch)")
    if which.contains(where: { $0.hasPrefix("exp") }) { print("   new per text: passes \(f(Double(st.passes) / runs)) exact tokens \(f(Double(st.exactTokens) / runs)) close choices \(f(Double(st.ties) / runs, 2)) changed \(st.wrongTies)") }
}

/// Finds the texts where the last writer looks slowest against the first, then measures those again with many rounds.
@MainActor func slowest(style: String, texts: [String], which: [String], keep: Int) async {
    let e = Engines(style: style); await e.prepare(prefix: false); for w in which { for t in texts.prefix(2) { _ = await e.run(w, t) } }
    var ratio: [(Int, Double)] = []
    for (i, t) in texts.enumerated() { let a = await e.run(which[0], t).1, b = await e.run(which.last!, t).1; ratio.append((i, b / a)) }
    for (i, first) in ratio.sorted(by: { $0.1 > $1.1 }).prefix(keep) { var x: [Double] = [], y: [Double] = []
        for r in 0..<9 { if r % 2 == 0 { x.append(await e.run(which[0], texts[i]).1); y.append(await e.run(which.last!, texts[i]).1) } else { y.append(await e.run(which.last!, texts[i]).1); x.append(await e.run(which[0], texts[i]).1) } }
        print("SLOWEST \(style) first look \(f(first, 2)) -> measured \(f(median(x))) to \(f(median(y))) ms, ratio \(f(median(y) / median(x), 2)): \(texts[i].prefix(110))") }
}
