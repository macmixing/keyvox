import Foundation
@preconcurrency import llama
import KeyVoxStyleRewrite
import KeyVoxVibesAdapters
setvbuf(stdout, nil, _IOLBF, 0)
setpriority(PRIO_PROCESS, 0, 15)
let modelPath = NSHomeDirectory() + "/Library/Application Support/KeyVox/Models/rewrite/qwen2-5-0-5b-instruct/qwen2.5-0.5b-instruct-q4_k_m.gguf"
let polished = KeyVoxVibesAdapterCatalog.url(for: .polished)!.path, casual = KeyVoxVibesAdapterCatalog.url(for: .casual)!.path
let args = CommandLine.arguments
if ProcessInfo.processInfo.environment["LLAMALOG"] == nil { llama_log_set({ _, _, _ in }, nil) }
let texts = try! JSONDecoder().decode([String: [String]].self, from: Data(contentsOf: URL(fileURLWithPath: "/private/tmp/keyvox-vibes10x/mac/texts.json")))
let sample = texts["w44"]![0]
switch args[1] {
case "micro":
    GPUClock.shared.install()
    let fa = args.contains("--nofa") ? LLAMA_FLASH_ATTN_TYPE_DISABLED : LLAMA_FLASH_ATTN_TYPE_AUTO
    let raw = Raw(model: modelPath, adapter: args.contains("--noadapter") ? nil : polished, ub: args.contains("--ub128") ? 128 : 512, fa: fa)
    let quick = args.contains("--quick")
    print(args.dropFirst(2).joined(separator: " "), terminator: " ")
    micro(raw, sizes: quick ? [1, 8, 64, 200] : [1,2,3,4,6,8,9,12,16,24,32,48,64,96,128,256,512], rounds: quick ? 15 : 9, system: StyleRewriteDictationConfiguration.polishedLoRASystemPrompt, text: sample)
case "probe":
    let from = args.count > 4 ? Int(args[4]) ?? 0 : 0, count = Int(args[3])!, style = args[2]
    let raw = Raw(model: modelPath, adapter: style == "polished" ? polished : casual)
    probe(raw, system: style == "polished" ? StyleRewriteDictationConfiguration.polishedLoRASystemPrompt : StyleRewriteDictationConfiguration.casualLoRASystemPrompt, texts: Array(texts["identity"]!.dropFirst(from).prefix(count)), keepRows: args.contains("--rows"))
case "compare": // style set count rounds which[,which] [--prefix]
    var list = Array(texts[args[3]]!.prefix(Int(args[4])!))
    if args.contains("--good"), let d = try? Data(contentsOf: URL(fileURLWithPath: "/private/tmp/keyvox-vibes10x/mac/ref-\(args[2])-\(args[3]).json")) { let ref = try! JSONDecoder().decode([String: String].self, from: d); list = Array(texts[args[3]]!.indices.filter { ref["\($0)"].map { !$0.hasPrefix("ERR") } ?? false }.prefix(Int(args[4])!).map { texts[args[3]]![$0] }) }
    await compare(style: args[2], set: args[3], texts: list, rounds: Int(args[5])!, which: args[6].split(separator: ",").map(String.init), prefix: args.contains("--prefix"))
case "ref": await reference(style: args[2], set: args[3], texts: texts[args[3]]!, range: Int(args[4])!..<Int(args[5])!)
case "check": await check(style: args[2], set: args[3], texts: texts[args[3]]!, which: args[4], lead: Float(args[5])!)
case "timeline": // style rounds which sets [--change] [--prefix]
    let style = StyleRewriteStyle(rawValue: args[2])!
    func good(_ set: String, _ n: Int) -> [String] { // texts the model finishes on develop
        guard let d = try? Data(contentsOf: URL(fileURLWithPath: "/private/tmp/keyvox-vibes10x/mac/ref-\(style == .polished ? "polished" : "casual")-\(set).json")), let ref = try? JSONDecoder().decode([String: String].self, from: d) else { return Array(texts[set]!.prefix(n)) }
        return Array(texts[set]!.indices.filter { ref["\($0)"].map { !$0.hasPrefix("ERR") } ?? false }.prefix(n).map { texts[set]![$0] }) }
    let sets = args[5].split(separator: ",").map { item in let p = item.split(separator: ":"); return (String(p[0]), good(String(p[0]), Int(p[1])!)) }
    await timeline(style: style, sets: sets, rounds: Int(args[3])!, which: args[4].split(separator: ",").map(String.init), prewarm: !args.contains("--change"), prefix: args.contains("--prefix"))
case "cold": print("build 2", terminator: " "); await cold(args[2])
case "limits": await limits(style: args[2], texts: Array(texts["identity"]!.prefix(Int(args[3])!)), which: args[4])
case "cancel": await cancels(style: args[2], texts: Array(texts["identity"]!.prefix(100)), which: args[4], rounds: Int(args[3])!)
case "burn": burn(seconds: Double(args[2])!)
case "memory": await memory(args[2], Array(texts["cand100"]!.prefix(4)))
case "warm": let a = now(); ggml_backend_load_all(); if let d = ggml_backend_dev_by_type(GGML_BACKEND_DEVICE_TYPE_GPU), let b = ggml_backend_dev_init(d, nil) { ggml_backend_free(b) }; print("shader library only: \(f(now() - a)) ms, footprint \(f(footprintMB())) MB")
case "first": await firstUse(warm: args[2] == "warm", lead: Double(args[3])!)
case "load":
    var t: [String: [Double]] = [:]
    for r in 0..<8 { for (name, check, ctx) in [("today", true, UInt32(32768)), ("no tensor check", false, 32768), ("small context", true, 1024), ("both", false, 1024)] { let a = now(); let raw = Raw(model: modelPath, adapter: polished, nCtx: ctx, check: check); let b = now(); _ = raw.vocab; if r > 0 { t[name, default: []].append(b - a) } } }
    print("load ms:", t.map { "\($0.key) \(f(median($0.value)))" })
case "slowest": await slowest(style: args[2], texts: Array(texts["proof"]!.dropFirst(Int(args[3])!).prefix(Int(args[4])!)), which: ["dev", "new"], keep: 6)
default: print("?")
}
