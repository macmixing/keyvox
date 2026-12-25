import SwiftUI
import KeyVoxCore

enum DictionarySortMode: String, CaseIterable, Identifiable {
    case alphabetical = "A-Z"
    case recentlyAdded = "Recently Added"

    var id: Self { self }

    var title: String {
        switch self {
        case .alphabetical:
            return String(localized: "A-Z", comment: "Dictionary sort option that orders entries alphabetically.")
        case .recentlyAdded:
            return String(localized: "Recently Added", comment: "Dictionary sort option that shows the newest entries first.")
        }
    }
}

extension SettingsView {
    var dictionarySettings: some View {
        VStack(alignment: .leading, spacing: 10) {

            SettingsCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .center, spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(MacAppTheme.iconFill)
                                .frame(width: 44, height: 44)

                            Image(systemName: "text.book.closed.fill")
                                .font(.appFont(20))
                                .foregroundColor(.yellow)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Dictionary", comment: "Title of the Dictionary card in Settings.")
                                .font(.appFont(17))

                            Text("Add custom words, email addresses, and short phrases to improve transcription accuracy.", comment: "Description on the Dictionary card in Settings.")
                                .font(.appFont(12, variant: .light))
                                .foregroundColor(.secondary)
                                .lineSpacing(2)
                        }
                    }

                    if let warning = dictionaryStore.loadWarningMessage {
                        Text(warning)
                            .font(.appFont(11))
                            .foregroundColor(.red)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }

                    if let saveError = dictionaryStore.saveErrorMessage {
                        Text(saveError)
                            .font(.appFont(11))
                            .foregroundColor(.red)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }

                    if dictionaryStore.entries.isEmpty {
                        Text("No custom words added yet.", comment: "Empty state on the Dictionary card in Settings when no words were added.")
                            .font(.appFont(12, variant: .light))
                            .foregroundColor(.secondary)
                    } else {
                        HStack {
                            Spacer()
                            Picker("", selection: $dictionarySortMode) {
                                ForEach(DictionarySortMode.allCases) { mode in
                                    Text(mode.title).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 220)
                            .controlSize(.small)
                            .labelsHidden()
                            Spacer()
                        }

                        DictionaryEntryList(
                            entries: dictionaryStore.entries,
                            sortMode: dictionarySortMode,
                            onEdit: { dictionaryEditorMode = .edit($0) },
                            onDelete: { dictionaryDeleteTarget = $0 }
                        )
                        .equatable()
                    }
                }
            }
        }
    }
}
