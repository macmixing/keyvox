public enum ClipLookAssigner {
    public static func nextLook<RNG: RandomNumberGenerator>(
        forExistingClips existingClips: [Clip],
        using generator: inout RNG
    ) -> ClipLook {
        var shapeCounts: [ClipShape: Int] = Dictionary(
            uniqueKeysWithValues: ClipShape.allCases.map { ($0, 0) }
        )
        for clip in existingClips {
            shapeCounts[clip.shape, default: 0] += 1
        }

        let minimumShapeCount = shapeCounts.values.min() ?? 0
        let candidateShapes = ClipShape.allCases.filter {
            shapeCounts[$0, default: 0] == minimumShapeCount
        }
        let chosenShape = pickRandomElement(from: candidateShapes, using: &generator)

        var colorCounts: [ClipColor: Int] = Dictionary(
            uniqueKeysWithValues: ClipColor.allCases.map { ($0, 0) }
        )
        for clip in existingClips where clip.shape == chosenShape {
            colorCounts[clip.color, default: 0] += 1
        }

        let minimumColorCount = colorCounts.values.min() ?? 0
        let candidateColors = ClipColor.allCases.filter {
            colorCounts[$0, default: 0] == minimumColorCount
        }
        let chosenColor = pickRandomElement(from: candidateColors, using: &generator)

        return ClipLook(shape: chosenShape, color: chosenColor)
    }

    public static func nextLook(forExistingClips existingClips: [Clip]) -> ClipLook {
        var generator = SystemRandomNumberGenerator()
        return nextLook(forExistingClips: existingClips, using: &generator)
    }

    private static func pickRandomElement<Element, RNG: RandomNumberGenerator>(
        from elements: [Element],
        using generator: inout RNG
    ) -> Element {
        if elements.count == 1 {
            return elements[0]
        }
        let index = Int.random(in: 0..<elements.count, using: &generator)
        return elements[index]
    }
}
