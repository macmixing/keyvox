/// The positions of the dictionary entries that share a key, stored without a separate allocation per key.
struct DictionaryEntryPositions {
    private struct Link {
        let position: Int32
        let previous: Int32
    }

    private static let end: Int32 = -1

    private var latestLinkByKey: [String: Int32] = [:]
    private var links: [Link] = []

    init(minimumCapacity: Int) {
        latestLinkByKey.reserveCapacity(minimumCapacity)
        links.reserveCapacity(minimumCapacity)
    }

    mutating func insert(_ position: Int, for key: String) {
        links.append(Link(position: Int32(position), previous: latestLinkByKey[key] ?? Self.end))
        latestLinkByKey[key] = Int32(links.count - 1)
    }

    func contains(_ key: String) -> Bool {
        latestLinkByKey[key] != nil
    }

    func append(positionsFor key: String, to positions: inout [Int]) {
        guard let latest = latestLinkByKey[key] else { return }
        append(chainFrom: latest, to: &positions)
    }

    func append(positionsWhere isIncluded: (_ key: String) -> Bool, to positions: inout [Int]) {
        for (key, latest) in latestLinkByKey where isIncluded(key) {
            append(chainFrom: latest, to: &positions)
        }
    }

    private func append(chainFrom latest: Int32, to positions: inout [Int]) {
        var link = latest
        while link != Self.end {
            positions.append(Int(links[Int(link)].position))
            link = links[Int(link)].previous
        }
    }
}
