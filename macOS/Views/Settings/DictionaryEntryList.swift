import SwiftUI
import KeyVoxCore

struct DictionaryEntryList: View, Equatable {
    private static let rowSpacing: CGFloat = 8

    let entries: [DictionaryEntry]
    let sortMode: DictionarySortMode
    let onEdit: (DictionaryEntry) -> Void
    let onDelete: (DictionaryEntry) -> Void

    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var isSwitchControlEnabled

    /// The callbacks are left out because they are new on every settings update and would defeat the comparison.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.sortMode == rhs.sortMode && lhs.entries == rhs.entries
    }

    var body: some View {
        if Self.buildsEveryRow(voiceOver: isVoiceOverEnabled, switchControl: isSwitchControlEnabled) {
            VStack(spacing: Self.rowSpacing) {
                rows
            }
        } else {
            // Each row carries its own gap because the lazy stack misjudges its height after a jump when it adds the spacing.
            LazyVStack(spacing: 0) {
                rows.padding(.bottom, Self.rowSpacing)
            }
            .padding(.bottom, -Self.rowSpacing)
            .transaction { transaction in
                // Lazy rows otherwise move the scroll position when words are added or removed above the visible ones.
                if #available(macOS 15, *) {
                    transaction.scrollContentOffsetAdjustmentBehavior = .disabled
                }
            }
        }
    }

    /// Assistive technologies can only read rows that exist, and keeping the scroll position with lazy rows needs macOS 15.
    static func buildsEveryRow(voiceOver: Bool, switchControl: Bool) -> Bool {
        guard #available(macOS 15, *) else { return true }
        return voiceOver || switchControl
    }

    private var rows: some View {
        ForEach(sortedEntries) { entry in
            DictionaryEntryRow(
                entry: entry,
                onEdit: { onEdit(entry) },
                onDelete: { onDelete(entry) }
            )
        }
    }

    private var sortedEntries: [DictionaryEntry] {
        switch sortMode {
        case .alphabetical:
            return entries.sorted {
                let order = $0.phrase.localizedCaseInsensitiveCompare($1.phrase)
                if order == .orderedSame {
                    return $0.id.uuidString < $1.id.uuidString
                }
                return order == .orderedAscending
            }
        case .recentlyAdded:
            return entries.reversed()
        }
    }
}

private struct DictionaryEntryRow: View {
    let entry: DictionaryEntry
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var isHovered = false
    @State private var isEditHovered = false
    @State private var isDeleteHovered = false

    var body: some View {
        HStack(spacing: 12) {
            Text(entry.phrase)
                .font(.appFont(13, variant: .light))
                .foregroundColor(.white)
                .lineLimit(1)

            Spacer(minLength: 12)

            HStack(spacing: 10) {
                Button(action: onEdit) {
                    Image(systemName: "pencil")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(isEditHovered ? 1.0 : 0.88))
                }
                .buttonStyle(.plain)
                .onHover { isEditHovered = $0 }

                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.red.opacity(isDeleteHovered ? 1.0 : 0.88))
                }
                .buttonStyle(.plain)
                .onHover { isDeleteHovered = $0 }
            }
            .opacity(isHovered ? 1 : 0)
            .allowsHitTesting(isHovered)
            .animation(.easeInOut(duration: 0.12), value: isHovered)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isHovered ? MacAppTheme.rowPressedFill : MacAppTheme.rowFill)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(isHovered ? MacAppTheme.rowPressedStroke : MacAppTheme.rowStroke, lineWidth: 1)
                )
        )
        .onHover { isHovered = $0 }
    }
}
