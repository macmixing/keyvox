import Foundation
import KeyVoxVoiceActivity

struct WhisperSpeechRangePlanner: Sendable {
    struct FrameRange: Equatable, Sendable {
        let startFrame: Int
        let endFrame: Int

        var isEmpty: Bool {
            endFrame <= startFrame
        }
    }

    struct PlannedRanges: Equatable, Sendable {
        let ranges: [FrameRange]
        let trailingPaddingMilliseconds: Int
    }

    private let sampleRate: Double

    init(sampleRate: Double = 16_000) {
        self.sampleRate = sampleRate
    }

    func ranges(
        for chunk: AudioParagraphChunker.Chunk,
        speechSegments: [VoiceActivitySegment],
        audioFrameCount: Int,
        additionalPaddingMilliseconds: Int = 0
    ) -> [FrameRange] {
        planRanges(
            for: chunk,
            speechSegments: speechSegments,
            audioFrameCount: audioFrameCount,
            additionalPaddingMilliseconds: additionalPaddingMilliseconds
        ).ranges
    }

    func planRanges(
        for chunk: AudioParagraphChunker.Chunk,
        speechSegments: [VoiceActivitySegment],
        audioFrameCount: Int,
        additionalPaddingMilliseconds: Int = 0,
        speechPaddingMilliseconds: Int = 0
    ) -> PlannedRanges {
        guard audioFrameCount > 0 else {
            return PlannedRanges(ranges: [], trailingPaddingMilliseconds: 0)
        }

        let chunkStartFrame = max(0, min(chunk.startFrame, audioFrameCount))
        let chunkEndFrame = max(chunkStartFrame, min(chunk.endFrame, audioFrameCount))
        guard chunkEndFrame > chunkStartFrame else {
            return PlannedRanges(ranges: [], trailingPaddingMilliseconds: 0)
        }

        let paddingFrames = max(
            0,
            Int((Double(additionalPaddingMilliseconds) / 1_000.0 * sampleRate).rounded())
        )
        let vadPaddingFrames = max(
            0,
            Int((Double(speechPaddingMilliseconds) / 1_000.0 * sampleRate).rounded())
        )

        var clippedRanges: [FrameRange] = []
        var lastOverlappingSegment: (startFrame: Int, endFrame: Int)?

        for segment in speechSegments {
            guard let segmentStartFrame = frameIndex(forCentiseconds: segment.startTime),
                  let segmentEndFrame = frameIndex(forCentiseconds: segment.endTime) else {
                continue
            }

            // Only include segments that actually overlap the chunk before padding expansion.
            guard min(chunkEndFrame, segmentEndFrame) > max(chunkStartFrame, segmentStartFrame) else {
                continue
            }

            let startFrame = max(chunkStartFrame, segmentStartFrame - paddingFrames)
            let endFrame = min(chunkEndFrame, segmentEndFrame + paddingFrames)
            guard endFrame > startFrame else { continue }

            clippedRanges.append(FrameRange(startFrame: startFrame, endFrame: endFrame))
            if let currentLast = lastOverlappingSegment {
                if segmentEndFrame > currentLast.endFrame ||
                    (segmentEndFrame == currentLast.endFrame && segmentStartFrame > currentLast.startFrame) {
                    lastOverlappingSegment = (segmentStartFrame, segmentEndFrame)
                }
            } else {
                lastOverlappingSegment = (segmentStartFrame, segmentEndFrame)
            }
        }

        let mergedRanges = mergeOverlappingRanges(clippedRanges)
        guard let finalRange = mergedRanges.last,
              let finalSegment = lastOverlappingSegment else {
            return PlannedRanges(ranges: [], trailingPaddingMilliseconds: 0)
        }

        let unpaddedClampedEnd = min(chunkEndFrame, finalSegment.endFrame)
        let retainedAdditionalFrames = max(0, finalRange.endFrame - unpaddedClampedEnd)

        let retainedVadFrames: Int
        if finalSegment.endFrame < audioFrameCount, vadPaddingFrames > 0 {
            let vadPadStart = max(
                finalSegment.startFrame,
                max(chunkStartFrame, finalSegment.endFrame - vadPaddingFrames)
            )
            let vadPadEnd = min(chunkEndFrame, finalSegment.endFrame)
            retainedVadFrames = max(0, vadPadEnd - vadPadStart)
        } else {
            // Segment hit recording end, so Silero's trailing pad may have been clipped to real speech.
            retainedVadFrames = 0
        }

        let totalRetainedFrames = retainedAdditionalFrames + retainedVadFrames
        let retainedMilliseconds = Int((Double(totalRetainedFrames) / sampleRate * 1_000.0).rounded())
        return PlannedRanges(
            ranges: mergedRanges,
            trailingPaddingMilliseconds: retainedMilliseconds
        )
    }

    func compactedFrames(
        from audioFrames: [Float],
        ranges: [FrameRange],
        maximumInterRangeSilenceMilliseconds: Int
    ) -> [Float] {
        guard !audioFrames.isEmpty else { return [] }

        let validRanges = mergeOverlappingRanges(
            ranges.compactMap { range in
                let startFrame = max(0, min(range.startFrame, audioFrames.count))
                let endFrame = max(startFrame, min(range.endFrame, audioFrames.count))
                let clippedRange = FrameRange(startFrame: startFrame, endFrame: endFrame)
                return clippedRange.isEmpty ? nil : clippedRange
            }
        )
        guard !validRanges.isEmpty else { return [] }

        let maximumInterRangeSilenceFrames = max(
            0,
            Int(
                (Double(maximumInterRangeSilenceMilliseconds) / 1_000.0 * sampleRate)
                    .rounded()
            )
        )
        let totalRangeFrames = validRanges.reduce(0) { $0 + ($1.endFrame - $1.startFrame) }
        let separatorCount = max(0, validRanges.count - 1) * maximumInterRangeSilenceFrames
        var compacted = [Float]()
        compacted.reserveCapacity(min(audioFrames.count, totalRangeFrames + separatorCount))

        let taperFrames = max(1, Int((0.015 * sampleRate).rounded()))

        for (index, range) in validRanges.enumerated() {
            if index > 0 {
                let previousRange = validRanges[index - 1]
                let sourceGapFrames = max(0, range.startFrame - previousRange.endFrame)
                let separatorFrames = min(sourceGapFrames, maximumInterRangeSilenceFrames)
                if separatorFrames > 0 {
                    if sourceGapFrames <= maximumInterRangeSilenceFrames {
                        compacted.append(contentsOf: audioFrames[previousRange.endFrame..<range.startFrame])
                    } else {
                        let leftCount = separatorFrames / 2
                        let rightCount = separatorFrames - leftCount
                        appendFadedOut(
                            audioFrames[previousRange.endFrame..<(previousRange.endFrame + leftCount)],
                            taperFrames: taperFrames,
                            into: &compacted
                        )
                        appendFadedIn(
                            audioFrames[(range.startFrame - rightCount)..<range.startFrame],
                            taperFrames: taperFrames,
                            into: &compacted
                        )
                    }
                }
            }

            compacted.append(contentsOf: audioFrames[range.startFrame..<range.endFrame])
        }

        return compacted
    }

    private func appendFadedOut(
        _ slice: ArraySlice<Float>,
        taperFrames: Int,
        into destination: inout [Float]
    ) {
        let count = slice.count
        guard count > 0 else { return }
        let fadeCount = min(taperFrames, count)
        let unchangedCount = count - fadeCount
        let baseIndex = slice.startIndex
        if unchangedCount > 0 {
            destination.append(contentsOf: slice[baseIndex..<(baseIndex + unchangedCount)])
        }
        for offset in 0..<fadeCount {
            // Raised-cosine fade from 1.0 down to 0.0 at the splice midpoint.
            let progress = Float(offset + 1) / Float(fadeCount)
            #if os(Android)
            let gain = Float(0.5 * (1.0 + cos(Double.pi * Double(progress))))
            #else
            let gain = 0.5 * (1.0 + cos(Float.pi * progress))
            #endif
            destination.append(slice[baseIndex + unchangedCount + offset] * gain)
        }
    }

    private func appendFadedIn(
        _ slice: ArraySlice<Float>,
        taperFrames: Int,
        into destination: inout [Float]
    ) {
        let count = slice.count
        guard count > 0 else { return }
        let fadeCount = min(taperFrames, count)
        let baseIndex = slice.startIndex
        for offset in 0..<fadeCount {
            // Raised-cosine fade from 0.0 up to 1.0 away from the splice midpoint.
            let progress = Float(offset) / Float(fadeCount)
            #if os(Android)
            let gain = Float(0.5 * (1.0 - cos(Double.pi * Double(progress))))
            #else
            let gain = 0.5 * (1.0 - cos(Float.pi * progress))
            #endif
            destination.append(slice[baseIndex + offset] * gain)
        }
        if count > fadeCount {
            destination.append(contentsOf: slice[(baseIndex + fadeCount)..<slice.endIndex])
        }
    }

    private func frameIndex(forCentiseconds timeCentiseconds: Float) -> Int? {
        let scaledTime = Double(timeCentiseconds) / 100.0 * sampleRate
        guard timeCentiseconds.isFinite,
              scaledTime.isFinite,
              scaledTime >= 0,
              scaledTime <= Double(Int.max) else {
            return nil
        }

        return Int(scaledTime.rounded())
    }

    private func mergeOverlappingRanges(_ ranges: [FrameRange]) -> [FrameRange] {
        let sortedRanges = ranges
            .filter { !$0.isEmpty }
            .sorted {
                if $0.startFrame == $1.startFrame {
                    return $0.endFrame < $1.endFrame
                }
                return $0.startFrame < $1.startFrame
            }

        var merged: [FrameRange] = []
        merged.reserveCapacity(sortedRanges.count)

        for range in sortedRanges {
            guard let previous = merged.last else {
                merged.append(range)
                continue
            }

            guard range.startFrame <= previous.endFrame else {
                merged.append(range)
                continue
            }

            merged[merged.count - 1] = FrameRange(
                startFrame: previous.startFrame,
                endFrame: max(previous.endFrame, range.endFrame)
            )
        }

        return merged
    }
}
