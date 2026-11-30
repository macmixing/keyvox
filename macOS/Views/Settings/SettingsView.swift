import Foundation
import SwiftUI
import KeyVoxCore
import KeyVoxPromotions

// MARK: - Main Settings View
@MainActor
struct SettingsView: View {
    static let preferredWindowSize = CGSize(width: 800, height: 600)
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject internal var transcriptionManager: TranscriptionManager

    @StateObject internal var appSettings = AppSettingsStore.shared
    @StateObject internal var weeklyWordStatsStore = AppServiceRegistry.shared.weeklyWordStatsStore
    @StateObject internal var promotionCenter = AppServiceRegistry.shared.promotionCenter
    @ObservedObject internal var downloader = ModelDownloader.shared
    @ObservedObject internal var localRewriteModelManager = AppServiceRegistry.shared.localRewriteModelManager
    @ObservedObject internal var audioDeviceManager = AudioDeviceManager.shared
    @ObservedObject internal var dictionaryStore = AppServiceRegistry.shared.dictionaryStore
    @StateObject internal var loginItemController = LoginItemController()
    @State internal var selectedTab: SettingsTab
    @State internal var showLegal = false
    @State internal var dictionaryEditorMode: DictionaryWordEditorMode?
    @State internal var dictionaryDeleteTarget: DictionaryEntry?
    @State internal var dictationModelDeleteTarget: DictationModelID?
    @State internal var isVibesAIDeleteConfirmationPresented = false
    @State internal var dictionarySortMode: DictionarySortMode = .alphabetical
    @State private var hasVisitedDictionaryTab = false

    init(initialTab: SettingsTab = .home) {
        _selectedTab = State(initialValue: initialTab)
    }

    var body: some View {
        ZStack {
            // Background
            MacAppTheme.screenBackground
                .ignoresSafeArea()
            
            HStack(spacing: 0) {
                // Sidebar
                sidebarView
                
                // Content Area
                contentView
            }

            // Dedicated drag surface that does not participate in content layout.
            VStack {
                HStack(spacing: 0) {
                    Color.clear
                        .contentShape(Rectangle())
                        .keyVoxWindowDragGesture(allowsActivationEvents: true)

                    Color.clear
                        .frame(width: 64)
                        .allowsHitTesting(false)
                }
                .frame(height: 54)

                Spacer()
            }
            
            // Close Button (Fixed at top right)
            VStack {
                HStack {
                    Spacer()
                    Button(action: {
                        NSApp.keyWindow?.orderOut(nil)
                        DockIconVisibilityController.shared.syncActivationPolicy()
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 24))
                            .foregroundColor(MacAppTheme.closeButtonForeground)
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 20)
                    .padding(.top, 15)
                }
                Spacer()
            }
        }
        .frame(width: Self.preferredWindowSize.width, height: Self.preferredWindowSize.height)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showLegal) {
            LegalView()
        }
        .sheet(item: $dictionaryEditorMode) { mode in
            DictionaryWordEditorView(
                mode: mode,
                dictionaryStore: dictionaryStore,
                onSave: {
                    if case .add = mode, dictionarySortMode != .recentlyAdded {
                        dictionarySortMode = .recentlyAdded
                    }
                }
            )
        }
        .sheet(item: $dictionaryDeleteTarget) { entry in
            ConfirmDeletePromptView(
                config: ConfirmDeletePromptConfig(
                    title: String(localized: "Delete Entry?", comment: "Title of the confirmation prompt for deleting a dictionary word in Settings."),
                    message: String(localized: "This dictionary entry will be removed from KeyVox.", comment: "Message of the confirmation prompt for deleting a dictionary word in Settings. KeyVox is a brand name and stays in English.")
                ),
                onConfirm: {
                    dictionaryStore.delete(id: entry.id)
                    dictionaryDeleteTarget = nil
                },
                onCancel: {
                    dictionaryDeleteTarget = nil
                }
            )
        }
        .sheet(item: $dictationModelDeleteTarget) { modelID in
            let displayName = DictationModelCatalog.descriptor(for: modelID).displayName

            ConfirmDeletePromptView(
                config: ConfirmDeletePromptConfig(
                    title: String(localized: "Delete \(displayName)?", comment: "Title of the confirmation prompt for deleting a dictation model in Settings. %@ is the model's name."),
                    message: String(localized: "\(displayName) will be removed from this Mac.", comment: "Message of the confirmation prompt for deleting a dictation model in Settings. %@ is the model's name.")
                ),
                onConfirm: {
                    downloader.deleteModel(withID: modelID)
                    dictationModelDeleteTarget = nil
                },
                onCancel: {
                    dictationModelDeleteTarget = nil
                }
            )
        }
        .sheet(isPresented: $isVibesAIDeleteConfirmationPresented) {
            ConfirmDeletePromptView(
                config: ConfirmDeletePromptConfig(
                    title: SettingsVibesAIInstallCardCopy.deleteConfirmationTitle,
                    message: SettingsVibesAIInstallCardCopy.deleteConfirmationMessage
                ),
                onConfirm: {
                    localRewriteModelManager.deleteModel()
                    isVibesAIDeleteConfirmationPresented = false
                },
                onCancel: {
                    isVibesAIDeleteConfirmationPresented = false
                }
            )
        }
        .onAppear {
            weeklyWordStatsStore.refreshWeeklyWordStatsIfNeeded()
            promotionCenter.refresh()
            appSettings.refreshSelectedMicrophoneFromDefaults()
            if selectedTab == .dictionary {
                hasVisitedDictionaryTab = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            promotionCenter.appDidBecomeActive()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            promotionCenter.appDidEnterBackground()
        }
        .onDisappear {
            if hasVisitedDictionaryTab {
                dictionaryStore.clearWarnings()
            }
        }
        .onChange(of: selectedTab) { newTab in
            if newTab == .dictionary {
                hasVisitedDictionaryTab = true
            }
        }
    }
    
    private var contentView: some View {
        ZStack(alignment: .bottomTrailing) {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    switch selectedTab {
                    case .home:
                        homeSettings
                    case .dictionary:
                        dictionaryTabSettings
                    case .style:
                        styleSettings
                    case .settings:
                        moreSettings
                    }
                }
                .padding(.horizontal, 40)
                .padding(.top, 32)
                .padding(.bottom, 40)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)

            if showsDictionaryFloatingAddButton {
                DictionaryFloatingAddButton {
                    dictionaryEditorMode = .add
                }
                .padding(.trailing, 28)
                .padding(.bottom, 24)
                .transition(
                    .asymmetric(
                        insertion: .scale(scale: 0.82)
                            .combined(with: .opacity),
                        removal: .identity
                    )
                )
            }
        }
        .animation(.spring(response: 0.26, dampingFraction: 0.72), value: showsDictionaryFloatingAddButton)
    }

    private var showsDictionaryFloatingAddButton: Bool {
        selectedTab == .dictionary && dictionaryEditorMode == nil
    }
}

#Preview {
    SettingsView()
        .environmentObject(AppServiceRegistry.shared.transcriptionManager)
}
