import Foundation
import LIExp
/// Writes develop's answers once, then checks other writers against them.
@MainActor func reference(style: String, set: String, texts: [String], range: Range<Int>) async {
    let e = Engines(style: style), url = URL(fileURLWithPath: "/private/tmp/keyvox-vibes10x/mac/ref-\(style)-\(set).json")
    var out = (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))) ?? [:]; let a = now(); var last = a
    for i in range.clamped(to: texts.indices) where out["\(i)"] == nil { out["\(i)"] = await e.run("dev", texts[i]).0
        if now() - last > 20000 { last = now(); try! JSONEncoder().encode(out).write(to: url, options: .atomic) } }
    try! JSONEncoder().encode(out).write(to: url, options: .atomic); print("\(style) \(set) have \(out.count) in \(f((now() - a) / 1000)) s")
}
@MainActor func check(style: String, set: String, texts: [String], which: String, lead: Float) async {
    let e = Engines(style: style); e.lead = lead; let ref = try! JSONDecoder().decode([String: String].self, from: Data(contentsOf: URL(fileURLWithPath: "/private/tmp/keyvox-vibes10x/mac/ref-\(style)-\(set).json")))
    var bad = 0, n = 0, errors = 0; let a = now(); LIExp.LlamaLocalLanguageModel.stats = (0, 0, 0, 0); var words = 0
    let part = CommandLine.arguments.count > 7 ? Int(CommandLine.arguments[6])!..<Int(CommandLine.arguments[7])! : 0..<100000
    for (k, want) in ref.filter({ part.contains(Int($0.key)!) }).sorted(by: { Int($0.key)! < Int($1.key)! }) { let t = texts[Int(k)!]; let got = await e.run(which, t).0; n += 1; words += want.split(separator: " ").count; if want.hasPrefix("ERR") { errors += 1 }
        if got != want { bad += 1; if bad <= 4 { print("MISMATCH \(k)\n  want \(want)\n  got  \(got)") } } }
    let s = LIExp.LlamaLocalLanguageModel.stats
    print("CHECK \(style) \(set) \(which) lead \(lead): \(bad) of \(n) differ (\(errors) references are errors, \(words) words), \(f((now() - a) / Double(n))) ms/text; close choices \(s.ties), changed by the exact pass \(s.wrongTies), exact tokens \(s.exactTokens), passes \(s.passes)"); if which.hasPrefix("exp") { print("   leads the wide pass got wrong:", wrongLeads()) }
}
