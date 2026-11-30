import Foundation

public struct PromotionIcon: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case systemImage
        case appBundleIcon
        case asset
    }

    public let kind: Kind
    public let name: String?

    public init(kind: Kind, name: String? = nil) {
        self.kind = kind
        self.name = name
    }
}

/// What a campaign's button does. A host shows a campaign only when it can perform its action;
/// a kind this package does not know drops just that campaign.
public enum PromotionAction: Codable, Equatable, Sendable {
    /// Opens a web page.
    case web(URL)
    /// Opens a screen in the app, by a name the host maps to its own navigation.
    case screen(String)

    private enum Kind: String, Codable {
        case web
        case screen
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case url
        case screen
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(Kind.self, forKey: .kind) {
        case .web:
            self = .web(try container.decode(URL.self, forKey: .url))
        case .screen:
            self = .screen(try container.decode(String.self, forKey: .screen))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .web(let url):
            try container.encode(Kind.web, forKey: .kind)
            try container.encode(url, forKey: .url)
        case .screen(let name):
            try container.encode(Kind.screen, forKey: .kind)
            try container.encode(name, forKey: .screen)
        }
    }
}

public struct PromotionSharing: Codable, Equatable, Sendable {
    public let url: URL
    public let title: String?

    public init(url: URL, title: String? = nil) {
        self.url = url
        self.title = title
    }
}
