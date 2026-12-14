import KeyVoxClips

extension KeyboardClipsDrawerView.Content {
    var filterOptions: ClipFilterOptions {
        ClipFilterOptions(sections.lazy.flatMap { $0.tiles }.compactMap(\.look))
    }

    /// Keep section indices stable, even for empty sections. Assets have no clip look.
    func filtered(by filter: ClipFilter) -> Self {
        guard filter.isActive else { return self }
        var result = self
        for index in sections.indices {
            result.sections[index].tiles = sections[index].tiles.filter { tile in
                tile.look.map(filter.matches) == true
            }
        }
        return result
    }

    /// Whether it holds Scratch, the one tile with no clip.
    var hasScratch: Bool {
        sections.contains { section in section.tiles.contains { $0.clipID == nil } }
    }

    /// Only Scratch, the one tile with no clip, while the Scratch filter is on; otherwise the
    /// clips the picks match.
    func filtered(by filters: KeyboardClipsDrawerView.Filters) -> Self {
        guard filters.scratch else { return filtered(by: filters.picks) }
        var result = self
        for index in sections.indices {
            result.sections[index].tiles = sections[index].tiles.filter { $0.clipID == nil }
        }
        return result
    }

    /// A search that only matches unstarred clips still gives the first result the lead slot.
    /// Scratch, last in its run, has a row of its own after the clips.
    func layoutSections(filtered: Bool) -> [KeyboardClipsDrawerLayout.Section] {
        let first = filtered ? sections.firstIndex { !$0.tiles.isEmpty } : nil
        return sections.enumerated().map { index, section in
            .init(
                count: section.tiles.count,
                leadsFullWidth: section.leadsFullWidth || index == first,
                trailsFullWidth: section.tiles.last.map { $0.clipID == nil } ?? false
            )
        }
    }
}
