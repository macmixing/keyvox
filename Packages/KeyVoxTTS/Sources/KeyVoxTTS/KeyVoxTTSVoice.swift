import Foundation

public enum KeyVoxTTSVoice: String, CaseIterable, Codable, Identifiable, Sendable {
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

    public var id: String { rawValue }
}
