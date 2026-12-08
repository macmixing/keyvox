import Foundation

public enum KeyboardRotationItem: Codable, Equatable, Hashable, Sendable {
    case clip(UUID)
    case scratch
}
