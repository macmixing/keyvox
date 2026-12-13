import Combine
import Foundation

/// One of the shared page look presets, or whether the Speak reader's dock shows, as iCloud syncs
/// it: the keys it travels under, where this device keeps the date it last changed, its default,
/// and how it is read from and written to `PageLookStore`. Each preset syncs as its raw value.
enum PageLookCloudSetting: CaseIterable {
    case textSize
    case theme
    case font
    case lineSpacing
    case dockVisibility

    var valueKey: String {
        switch self {
        case .textSize: return KeyVoxiCloudKeys.speakReaderTextSize
        case .theme: return KeyVoxiCloudKeys.speakReaderTheme
        case .font: return KeyVoxiCloudKeys.speakReaderFont
        case .lineSpacing: return KeyVoxiCloudKeys.speakReaderLineSpacing
        case .dockVisibility: return KeyVoxiCloudKeys.speakReaderDockVisibility
        }
    }

    var modifiedAtKey: String {
        switch self {
        case .textSize: return KeyVoxiCloudKeys.speakReaderTextSizeModifiedAt
        case .theme: return KeyVoxiCloudKeys.speakReaderThemeModifiedAt
        case .font: return KeyVoxiCloudKeys.speakReaderFontModifiedAt
        case .lineSpacing: return KeyVoxiCloudKeys.speakReaderLineSpacingModifiedAt
        case .dockVisibility: return KeyVoxiCloudKeys.speakReaderDockVisibilityModifiedAt
        }
    }

    var localModifiedAtKey: String {
        switch self {
        case .textSize: return UserDefaultsKeys.iCloud.speakReaderTextSizeLastModifiedAt
        case .theme: return UserDefaultsKeys.iCloud.speakReaderThemeLastModifiedAt
        case .font: return UserDefaultsKeys.iCloud.speakReaderFontLastModifiedAt
        case .lineSpacing: return UserDefaultsKeys.iCloud.speakReaderLineSpacingLastModifiedAt
        case .dockVisibility: return UserDefaultsKeys.iCloud.speakReaderDockVisibilityLastModifiedAt
        }
    }

    var defaultRawValue: String {
        switch self {
        case .textSize: return PageTextSize.default.rawValue
        case .theme: return PageTheme.default.rawValue
        case .font: return PageFont.default.rawValue
        case .lineSpacing: return PageLineSpacing.default.rawValue
        case .dockVisibility: return SpeakReaderDockVisibility.default.rawValue
        }
    }

    func rawValue(in store: PageLookStore) -> String {
        switch self {
        case .textSize: return store.textSize.rawValue
        case .theme: return store.theme.rawValue
        case .font: return store.font.rawValue
        case .lineSpacing: return store.lineSpacing.rawValue
        case .dockVisibility: return store.dockVisibility.rawValue
        }
    }

    func rawValuePublisher(in store: PageLookStore) -> AnyPublisher<String, Never> {
        switch self {
        case .textSize: return store.$textSize.map(\.rawValue).eraseToAnyPublisher()
        case .theme: return store.$theme.map(\.rawValue).eraseToAnyPublisher()
        case .font: return store.$font.map(\.rawValue).eraseToAnyPublisher()
        case .lineSpacing: return store.$lineSpacing.map(\.rawValue).eraseToAnyPublisher()
        case .dockVisibility: return store.$dockVisibility.map(\.rawValue).eraseToAnyPublisher()
        }
    }

    /// Applies a raw value from iCloud. One this version does not know, such as a preset a newer
    /// version added, becomes the default.
    func applyCloudRawValue(_ rawValue: String, to store: PageLookStore) {
        switch self {
        case .textSize: store.applyCloudTextSize(PageTextSize(rawValue: rawValue) ?? .default)
        case .theme: store.applyCloudTheme(PageTheme(rawValue: rawValue) ?? .default)
        case .font: store.applyCloudFont(PageFont(rawValue: rawValue) ?? .default)
        case .lineSpacing: store.applyCloudLineSpacing(PageLineSpacing(rawValue: rawValue) ?? .default)
        case .dockVisibility: store.applyCloudDockVisibility(SpeakReaderDockVisibility(rawValue: rawValue) ?? .default)
        }
    }
}
