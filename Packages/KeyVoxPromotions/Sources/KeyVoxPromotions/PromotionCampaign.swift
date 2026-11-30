import Foundation

public struct PromotionCampaign: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let targets: [PromotionTarget]
    public let icon: PromotionIcon
    public let title: String
    public let message: String
    public let buttonTitle: String?
    public let action: PromotionAction?
    public let sharing: PromotionSharing?
    public let startsAt: Date?
    public let endsAt: Date?
    public let localizations: [String: PromotionLocalizedCopy]?
    /// Facts about the user that must all hold for the campaign to show, such as a setting still
    /// being off; a host shows the campaign only while it reports every one of them.
    public let showWhile: [String]
    /// Whether the campaign stops showing once its button has been used.
    public let hideAfterAction: Bool
    /// Whether the card offers a close button that hides the campaign for good.
    public let dismissible: Bool

    /// Whether the user can make the campaign stop showing, with its close button or its button.
    public var canGoAway: Bool {
        dismissible || hideAfterAction
    }

    public init(
        id: String,
        targets: [PromotionTarget],
        icon: PromotionIcon,
        title: String,
        message: String,
        buttonTitle: String? = nil,
        action: PromotionAction? = nil,
        sharing: PromotionSharing? = nil,
        startsAt: Date? = nil,
        endsAt: Date? = nil,
        localizations: [String: PromotionLocalizedCopy]? = nil,
        showWhile: [String] = [],
        hideAfterAction: Bool = false,
        dismissible: Bool = false
    ) {
        self.id = id
        self.targets = targets
        self.icon = icon
        self.title = title
        self.message = message
        self.buttonTitle = buttonTitle
        self.action = action
        self.sharing = sharing
        self.startsAt = startsAt
        self.endsAt = endsAt
        self.localizations = localizations
        self.showWhile = showWhile
        self.hideAfterAction = hideAfterAction
        self.dismissible = dismissible
    }

    private enum CodingKeys: String, CodingKey {
        case id, targets, icon, title, message, buttonTitle, action, sharing, startsAt, endsAt, localizations, showWhile
        case hideAfterAction, dismissible
    }

    /// Reads leniently, so only what the campaign cannot show without drops it: its ID, title,
    /// message, button, dates, and conditions, since a condition it cannot read must not let the
    /// campaign show. A platform this package does not know is skipped, an icon it cannot read
    /// becomes the app icon, sharing it cannot read is left out, and wording for a language it
    /// cannot read is left out for that language alone.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        targets = try container.decode(PromotionLossyList<PromotionTarget>.self, forKey: .targets).elements
        icon = (try? container.decodeIfPresent(PromotionIcon.self, forKey: .icon)) ?? PromotionIcon(kind: .appBundleIcon)
        title = try container.decode(String.self, forKey: .title)
        message = try container.decode(String.self, forKey: .message)
        buttonTitle = try container.decodeIfPresent(String.self, forKey: .buttonTitle)
        action = try container.decodeIfPresent(PromotionAction.self, forKey: .action)
        sharing = try? container.decodeIfPresent(PromotionSharing.self, forKey: .sharing)
        startsAt = try container.decodeIfPresent(Date.self, forKey: .startsAt)
        endsAt = try container.decodeIfPresent(Date.self, forKey: .endsAt)
        localizations = (try? container.decodeIfPresent(
            PromotionLossyDictionary<PromotionLocalizedCopy>.self,
            forKey: .localizations
        ))?.flatMap { $0.values.isEmpty ? nil : $0.values }
        showWhile = try container.decodeIfPresent([String].self, forKey: .showWhile) ?? []
        hideAfterAction = (try? container.decodeIfPresent(Bool.self, forKey: .hideAfterAction)) ?? false
        dismissible = (try? container.decodeIfPresent(Bool.self, forKey: .dismissible)) ?? false
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(targets, forKey: .targets)
        try container.encode(icon, forKey: .icon)
        try container.encode(title, forKey: .title)
        try container.encode(message, forKey: .message)
        try container.encodeIfPresent(buttonTitle, forKey: .buttonTitle)
        try container.encodeIfPresent(action, forKey: .action)
        try container.encodeIfPresent(sharing, forKey: .sharing)
        try container.encodeIfPresent(startsAt, forKey: .startsAt)
        try container.encodeIfPresent(endsAt, forKey: .endsAt)
        try container.encodeIfPresent(localizations, forKey: .localizations)
        if !showWhile.isEmpty {
            try container.encode(showWhile, forKey: .showWhile)
        }
        if hideAfterAction {
            try container.encode(hideAfterAction, forKey: .hideAfterAction)
        }
        if dismissible {
            try container.encode(dismissible, forKey: .dismissible)
        }
    }
}
