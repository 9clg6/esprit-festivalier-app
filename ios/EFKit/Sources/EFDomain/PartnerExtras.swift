import Foundation

/// The site's partnership tiers (esprit-festivalier.fr/api/public/partnerships); only `editorial` is free.
public enum PartnerTier: String, Sendable, Codable, Hashable, CaseIterable {
    case editorial
    case miseEnAvant = "mise-en-avant"
    case reseaux
    case jeuConcours = "jeu-concours"

    public var isPaid: Bool { self != .editorial }

    /// An unknown id never breaks the catalog: it is a normal festival.
    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: raw) ?? .editorial
    }
}

/// A partner's short offer, shown as one plain row on the sheet.
public struct PartnerOffer: Sendable, Codable, Hashable {
    public let title: String
    public let detail: String
    public let url: URL?

    public init(title: String, detail: String, url: URL? = nil) {
        self.title = title
        self.detail = detail
        self.url = url
    }
}

/// What a partner festival adds to a normal one; every extra is optional.
public struct PartnerExtras: Sendable, Codable, Hashable {
    public let tier: PartnerTier
    public let offer: PartnerOffer?
    public let extraPhotos: [URL]
    public let about: String?

    public init(
        tier: PartnerTier = .miseEnAvant, offer: PartnerOffer? = nil, extraPhotos: [URL] = [], about: String? = nil
    ) {
        self.tier = tier
        self.offer = offer
        self.extraPhotos = extraPhotos
        self.about = about
    }

    private enum CodingKeys: String, CodingKey { case tier, offer, extraPhotos, about }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            tier: try values.decode(PartnerTier.self, forKey: .tier),
            offer: try values.decodeIfPresent(PartnerOffer.self, forKey: .offer),
            extraPhotos: try values.decodeIfPresent([URL].self, forKey: .extraPhotos) ?? [],
            about: try values.decodeIfPresent(String.self, forKey: .about))
    }
}
