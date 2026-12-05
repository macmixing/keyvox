import Foundation

/// How a toolbar layout is saved, in the App Group defaults the keyboard reads and in iCloud: the
/// space each button starts in by the button's raw value, as one JSON object with its keys in
/// order, so equal layouts are saved as equal text. Shared by the KeyVox app and the keyboard
/// extension.
nonisolated enum KeyboardToolbarLayoutStorage {
    static func rawValue(for layout: KeyboardToolbarLayout) -> String {
        let startSpaces = Dictionary(uniqueKeysWithValues: layout.startSpaces.map { ($0.key.rawValue, $0.value) })
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(startSpaces) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// The layout saved as `rawValue`. A button this version does not know, such as one a newer
    /// version added, is left out and its space is empty. Nothing saved, text that is no layout,
    /// or a layout that breaks the rules gives the starting layout for the number pad's hand
    /// setting (`KeyboardToolbarLayout.starting(isLeftHanded:)`).
    static func layout(fromRawValue rawValue: String?, isLeftHanded: Bool) -> KeyboardToolbarLayout {
        guard let rawValue,
              let saved = try? JSONDecoder().decode([String: Int].self, from: Data(rawValue.utf8)) else {
            return .starting(isLeftHanded: isLeftHanded)
        }
        var startSpaces: [KeyboardToolbarButton: Int] = [:]
        for (name, start) in saved {
            guard let button = KeyboardToolbarButton(rawValue: name) else { continue }
            startSpaces[button] = start
        }
        return KeyboardToolbarLayout(startSpaces: startSpaces) ?? .starting(isLeftHanded: isLeftHanded)
    }

    /// The layout saved in `defaults`.
    static func layout(in defaults: UserDefaults?, isLeftHanded: Bool) -> KeyboardToolbarLayout {
        layout(fromRawValue: defaults?.string(forKey: UserDefaultsKeys.keyboardToolbarLayout), isLeftHanded: isLeftHanded)
    }
}
