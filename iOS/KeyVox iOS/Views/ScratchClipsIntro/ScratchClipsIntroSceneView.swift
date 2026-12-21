import SwiftUI

/// The Scratch and Clips introduction's one page: the two features' marks over the title, the
/// tagline, and a row for each of Scratch, Clips, the keyboard, and syncing, arriving in turn the
/// way the first KeyVox Vibes page does. With Reduce Motion the page shows complete at once. Where the
/// page is too short for it, the marks shrink first, and then the page scrolls.
struct ScratchClipsIntroSceneView: View {
    private static let markSide: CGFloat = 60
    private static let compactMarkSide: CGFloat = 34

    private struct Row: Identifiable {
        let id: Int
        let heading: String
        let text: String
        /// What VoiceOver reads in place of `text`; nil for `text` itself.
        var spokenText: String?
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var marksOpacity: Double = 0
    @State private var marksScale: CGFloat = 0.7
    @State private var titleOpacity: Double = 0
    @State private var taglineOpacity: Double = 0
    @State private var rowRevealProgress = 0
    @State private var entranceTask: Task<Void, Never>?

    private var rows: [Row] {
        [
            Row(id: 0, heading: ClipsCopy.scratch, text: ScratchClipsIntroCopy.scratchRow),
            Row(
                id: 1,
                heading: KeyboardToolbarButton.clips.name,
                text: ScratchClipsIntroCopy.clipsRow(add: ClipsCopy.addSymbol),
                spokenText: ScratchClipsIntroCopy.clipsRow(add: ClipsCopy.addClip)
            ),
            Row(id: 2, heading: ScratchClipsIntroCopy.keyboardHeading, text: ScratchClipsIntroCopy.keyboardRow),
            Row(id: 3, heading: ScratchClipsIntroCopy.devicesHeading, text: ScratchClipsIntroCopy.devicesRow)
        ]
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            page(markSide: Self.markSide)
            page(markSide: Self.compactMarkSide)
            ScrollView {
                page(markSide: Self.compactMarkSide)
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 24)
        .onAppear(perform: startEntrance)
    }

    private func page(markSide: CGFloat) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)

            HStack(spacing: markSide / 3) {
                mark("keyvox-scratch-mark", side: markSide)
                mark("keyvox-clips-mark", side: markSide)
            }
            .opacity(marksOpacity)
            .scaleEffect(marksScale)
            .padding(.bottom, 14)
            .accessibilityHidden(true)

            Text(ScratchClipsIntroCopy.title)
                .font(.appFont(35, variant: .medium))
                .keyVoxVibesPageTitleTextSize()
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(titleOpacity)
                .accessibilityAddTraits(.isHeader)

            Text(ScratchClipsIntroCopy.tagline)
                .font(.appFont(17, variant: .light))
                .foregroundStyle(.white.opacity(0.78))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(taglineOpacity)
                .padding(.bottom, 10)

            VStack(spacing: 4) {
                ForEach(rows) { row in
                    rowView(row)
                        .opacity(row.id < rowRevealProgress ? 1 : 0)
                        .offset(y: row.id < rowRevealProgress ? 0 : 10)
                }
            }
            .padding(.bottom, 10)

            Spacer(minLength: 24)
        }
        .frame(maxWidth: .infinity)
    }

    private func mark(_ name: String, side: CGFloat) -> some View {
        Image(name)
            .resizable()
            .scaledToFit()
            .frame(width: side, height: side)
            .foregroundStyle(.white)
    }

    private func rowView(_ row: Row) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(row.heading)
                .font(.appFont(17, variant: .medium))
                .foregroundStyle(.yellow.opacity(0.7))

            Text(row.text)
                .font(.appFont(15, variant: .light))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(row.spokenText ?? row.text)
        }
        .padding(.leading, 17)
        .padding(.top, -3)
        .background(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.indigo.opacity(0.7))
                .frame(width: 3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, 10)
        .padding(.vertical, 7)
        .accessibilityElement(children: .combine)
    }

    /// Runs once. Coming back from the Toolbar screen shows the page as it was left, and an entrance
    /// still under way when that screen opened finishes behind it.
    private func startEntrance() {
        guard entranceTask == nil else { return }
        guard reduceMotion == false else {
            marksOpacity = 1
            marksScale = 1
            titleOpacity = 1
            taglineOpacity = 1
            rowRevealProgress = rows.count
            return
        }

        let rowCount = rows.count
        entranceTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.2))
            guard !Task.isCancelled else { return }

            withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) {
                marksOpacity = 1
                marksScale = 1
            }

            try? await Task.sleep(for: .seconds(0.35))
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.4)) {
                titleOpacity = 1
            }

            try? await Task.sleep(for: .seconds(0.15))
            guard !Task.isCancelled else { return }

            withAnimation(.easeOut(duration: 0.4)) {
                taglineOpacity = 1
            }

            for index in 0..<rowCount {
                try? await Task.sleep(for: .seconds(0.12))
                guard !Task.isCancelled else { return }

                withAnimation(.spring(response: 0.4, dampingFraction: 0.82)) {
                    rowRevealProgress = index + 1
                }
            }
        }
    }
}
