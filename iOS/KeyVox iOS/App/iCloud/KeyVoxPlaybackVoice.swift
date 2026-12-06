import Foundation

enum KeyVoxPlaybackVoice: String, CaseIterable, Identifiable, Codable, Sendable {
    case alba
    case anna
    case azelma
    case caroDavy = "caro_davy"
    case charles
    case eponine
    case fantine
    case george
    case jane
    case javert
    case keaton
    case marius
    case mary
    case michael
    case paul
    case violet

    var id: String { rawValue }

    static var userFacingCases: [Self] {
        allCases.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    // Raw values stay as stable internal codenames while displayName carries the branded UI label.
    var displayName: String {
        switch self {
        case .alba:
            return "Theo"
        case .anna:
            return "Jane"
        case .azelma:
            return "Anne"
        case .caroDavy:
            return "Alice"
        case .charles:
            return "Xavier"
        case .eponine:
            return "Sharon"
        case .fantine:
            return "Victoria"
        case .george:
            return "Link"
        case .jane:
            return "Missy"
        case .javert:
            return "Dean"
        case .keaton:
            return "Keaton"
        case .marius:
            return "Parker"
        case .mary:
            return "Juniper"
        case .michael:
            return "Luke"
        case .paul:
            return "Nathan"
        case .violet:
            return "Violet"
        }
    }
}
