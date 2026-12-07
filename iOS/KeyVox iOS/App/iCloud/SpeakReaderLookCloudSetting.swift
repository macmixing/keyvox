import Combine
import Foundation

/// One of the Speak reader's look presets, or whether its dock shows, as iCloud syncs it: the keys it travels under, where
/// this device keeps the date it last changed, its default, and how it is read from and written
/// to the look store. Each preset syncs as its raw value.
enum SpeakReaderLookCloudSetting: CaseIterable {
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
        case .textSize: return SpeakReaderTextSize.default.rawValue
        case .theme: return SpeakReaderTheme.default.rawValue
        case .font: return SpeakReaderFont.default.rawValue
        case .lineSpacing: return SpeakReaderLineSpacing.default.rawValue
        case .dockVisibility: return SpeakReaderDockVisibility.default.rawValue
        }
    }

    func rawValue(in store: SpeakReaderLookStore) -> String {
        switch self {
        case .textSize: return store.textSize.rawValue
        case .theme: return store.theme.rawValue
        case .font: return store.font.rawValue
        case .lineSpacing: return store.lineSpacing.rawValue
        case .dockVisibility: return store.dockVisibility.rawValue
        }
    }

    func rawValuePublisher(in store: SpeakReaderLookStore) -> AnyPublisher<String, Never> {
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
    func applyCloudRawValue(_ rawValue: String, to store: SpeakReaderLookStore) {
        switch self {
        case .textSize: store.applyCloudTextSize(SpeakReaderTextSize(rawValue: rawValue) ?? .default)
        case .theme: store.applyCloudTheme(SpeakReaderTheme(rawValue: rawValue) ?? .default)
        case .font: store.applyCloudFont(SpeakReaderFont(rawValue: rawValue) ?? .default)
        case .lineSpacing: store.applyCloudLineSpacing(SpeakReaderLineSpacing(rawValue: rawValue) ?? .default)
        case .dockVisibility: store.applyCloudDockVisibility(SpeakReaderDockVisibility(rawValue: rawValue) ?? .default)
        }
    }
}
