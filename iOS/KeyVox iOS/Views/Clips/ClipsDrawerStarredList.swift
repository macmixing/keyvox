import KeyVoxClips
import SwiftUI

/// The starred clips at the top of the Clips drawer, in the user's order. A long press lifts a
/// clip, a drag moves it while the others make room, with a tick each time it passes one, and
/// letting go puts it in its new place.
struct ClipsDrawerStarredList: View {
    static let spacing: CGFloat = 6
    private static let liftDuration: Double = 0.35

    private struct Lift: Equatable {
        let clipID: UUID
        var offset: CGFloat
    }

    let clips: [Clip]
    /// The drawer's namespace that matches each clip's row across its two lists.
    let rows: Namespace.ID
    let onOpen: (Clip) -> Void
    let onUnstar: (Clip) -> Void
    let onDelete: (Clip) -> Void
    let onMove: (UUID, Int) -> Void
    /// Called when a clip is lifted and when it is put down.
    let onReorderingChange: (Bool) -> Void

    @GestureState(resetTransaction: Transaction(animation: .spring(duration: 0.3)))
    private var lift: Lift?

    @Environment(\.appHaptics) private var appHaptics

    private var step: CGFloat {
        ClipsDrawerRow.height + Self.spacing
    }

    var body: some View {
        VStack(spacing: Self.spacing) {
            ForEach(Array(clips.enumerated()), id: \.element.id) { index, clip in
                ClipsDrawerRow(
                    clip: clip,
                    isStarred: true,
                    isLifted: lift?.clipID == clip.id,
                    onOpen: { onOpen(clip) },
                    onToggleStar: { onUnstar(clip) },
                    onDelete: { onDelete(clip) }
                )
                .matchedGeometryEffect(id: clip.id, in: rows)
                .offset(y: offset(at: index, of: clip.id))
                .zIndex(lift?.clipID == clip.id ? 1 : 0)
                .gesture(reorderGesture(for: clip, at: index))
                .id(clip.id)
            }
        }
        .onChange(of: lift != nil) { _, isReordering in
            onReorderingChange(isReordering)
        }
        .onChange(of: liftDestination) { oldDestination, newDestination in
            if oldDestination != nil, newDestination != nil {
                appHaptics.selection()
            }
        }
    }

    /// Where the lifted clip would land if it were let go now.
    private var liftDestination: Int? {
        guard let lift, let liftedIndex = clips.firstIndex(where: { $0.id == lift.clipID }) else { return nil }
        return destination(from: liftedIndex, offset: lift.offset)
    }

    /// Where the lifted clip would land: its own place moved by the whole steps it was dragged.
    private func destination(from index: Int, offset: CGFloat) -> Int {
        min(max(index + Int((offset / step).rounded()), 0), clips.count - 1)
    }

    private func offset(at index: Int, of clipID: UUID) -> CGFloat {
        guard let lift, let liftedIndex = clips.firstIndex(where: { $0.id == lift.clipID }),
              let target = liftDestination else { return 0 }
        if clipID == lift.clipID {
            return lift.offset
        }
        if liftedIndex < index, index <= target {
            return -step
        }
        if target <= index, index < liftedIndex {
            return step
        }
        return 0
    }

    private func reorderGesture(for clip: Clip, at index: Int) -> some Gesture {
        LongPressGesture(minimumDuration: Self.liftDuration)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
            .updating($lift) { value, lift, transaction in
                guard case .second(true, let drag) = value else { return }
                if lift == nil {
                    transaction.animation = .spring(duration: 0.25)
                }
                lift = Lift(clipID: clip.id, offset: drag?.translation.height ?? 0)
            }
            .onEnded { value in
                guard case .second(true, let drag) = value, let drag else { return }
                let target = destination(from: index, offset: drag.translation.height)
                guard target != index else { return }
                withAnimation(.spring(duration: 0.3)) {
                    onMove(clip.id, target)
                }
            }
    }
}
