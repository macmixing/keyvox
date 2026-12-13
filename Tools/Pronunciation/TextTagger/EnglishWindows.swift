import Foundation
import NaturalLanguage

// One document per input line. Never combine different messages or sentence IDs.
final class EnglishDocumentFilter {
    private let tokenizer = NLTokenizer(unit: .sentence)
    private let recognizer = NLLanguageRecognizer()

    init() {
        tokenizer.setLanguage(.english)
    }

    func sentences(_ line: String) -> String? {
        let fields = line.split(separator: "\t", maxSplits: 2)
        guard fields.count == 3 else { return nil }
        let text = String(fields[2])
        recognizer.reset()
        recognizer.processString(text)
        guard recognizer.dominantLanguage == .english else { return nil }
        tokenizer.string = text
        var sentences = [String]()
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            sentences.append(text[range].trimmingCharacters(in: .whitespacesAndNewlines))
            return true
        }
        return ([String(fields[0]), String(fields[1])] + sentences).joined(separator: "\t")
    }
}

// Dispatch contiguous batches, then write in source order so duplicates have a stable owner.
let filters = (0..<6).map { _ in EnglishDocumentFilter() }
let batchSize = 512
while true {
    let lines = Array(AnyIterator { readLine() }.prefix(filters.count * batchSize))
    if lines.isEmpty { break }
    let batches = (0..<filters.count).map { lines.dropFirst($0 * batchSize).prefix(batchSize) }
    let results = NSLock()
    var output = Array(repeating: [String](), count: filters.count)
    DispatchQueue.concurrentPerform(iterations: filters.count) { i in
        let filtered = batches[i].compactMap(filters[i].sentences)
        results.withLock { output[i] = filtered }
    }
    for batch in output {
        for line in batch { print(line) }
    }
}
