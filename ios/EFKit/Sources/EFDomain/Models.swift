import Foundation

/// When a festival happens: exact dates, or only the season the open data gives. Never both, never neither.
public enum FestivalTiming: Sendable, Hashable, Codable {
    case dates(start: Date, end: Date)
    case period(Period)

    /// The season of the open-data list, in calendar order.
    public enum Period: String, CaseIterable, Sendable, Hashable, Codable {
        case avantSaison = "avant-saison"
        case saison
        case apresSaison = "apres-saison"

        public var label: String {
            switch self {
            case .avantSaison: "Janvier – mai"
            case .saison: "Juin – août"
            case .apresSaison: "Septembre – décembre"
            }
        }
    }

    private enum CodingKeys: String, CodingKey { case startDate, endDate, period }

    /// Flat, like the contract: `startDate` + `endDate`, or `period`.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let start = try values.decodeIfPresent(Date.self, forKey: .startDate)
        let end = try values.decodeIfPresent(Date.self, forKey: .endDate)
        let period = try values.decodeIfPresent(Period.self, forKey: .period)
        switch (start, end, period) {
        case let (start?, end?, nil): self = .dates(start: start, end: end)
        case let (nil, nil, period?): self = .period(period)
        default:
            throw DecodingError.dataCorrupted(.init(
                codingPath: decoder.codingPath, debugDescription: "Expected startDate and endDate, or period, not both"))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .dates(let start, let end):
            try values.encode(start, forKey: .startDate)
            try values.encode(end, forKey: .endDate)
        case .period(let period): try values.encode(period, forKey: .period)
        }
    }
}

public struct Festival: Sendable, Codable, Hashable, Identifiable {
    public typealias ID = String

    public let id: ID
    public let name: String
    public let city: String
    /// French region, e.g. "Bretagne"; nil when the data does not give it.
    public let region: String?
    public let latitude: Double
    public let longitude: Double
    public let timing: FestivalTiming
    public let website: URL?
    public let description: String?
    public let imageURL: URL?
    public let imageCredit: String?
    public let genres: [String]
    /// The festival's page on esprit-festivalier.fr.
    public let pageURL: URL?
    public let ticketURL: URL?
    /// Set for a festival that partners with the app (STORY-094); nil for a normal festival.
    public let partner: PartnerExtras?

    /// Only paid tiers count: `editorial` is a normal festival.
    public var isPartner: Bool { partner?.tier.isPaid == true }

    /// nil for a festival known only by its period.
    public var startDate: Date? {
        if case .dates(let start, _) = timing { start } else { nil }
    }

    public var endDate: Date? {
        if case .dates(_, let end) = timing { end } else { nil }
    }

    /// A period-only festival is never over: nothing says it is.
    public func hasEnded(at now: Date) -> Bool { endDate.map { $0 < now } ?? false }

    /// The list order: dated festivals by start then name, then period-only ones by period then name.
    public static func startOrder(_ lhs: Festival, _ rhs: Festival) -> Bool {
        switch (lhs.timing, rhs.timing) {
        case let (.dates(lhsStart, _), .dates(rhsStart, _)): (lhsStart, lhs.name) < (rhsStart, rhs.name)
        case (.dates, .period): true
        case (.period, .dates): false
        case let (.period(lhsPeriod), .period(rhsPeriod)):
            (FestivalTiming.Period.allCases.firstIndex(of: lhsPeriod)!, lhs.name)
                < (FestivalTiming.Period.allCases.firstIndex(of: rhsPeriod)!, rhs.name)
        }
    }

    public init(
        id: ID, name: String, city: String, region: String? = nil, latitude: Double, longitude: Double,
        timing: FestivalTiming, website: URL? = nil, description: String? = nil,
        imageURL: URL? = nil, imageCredit: String? = nil, genres: [String] = [],
        pageURL: URL? = nil, ticketURL: URL? = nil, partner: PartnerExtras? = nil
    ) {
        self.id = id
        self.name = name
        self.city = city
        self.region = region
        self.latitude = latitude
        self.longitude = longitude
        self.timing = timing
        self.website = website
        self.description = description
        self.imageURL = imageURL
        self.imageCredit = imageCredit
        self.genres = genres
        self.pageURL = pageURL
        self.ticketURL = ticketURL
        self.partner = partner
    }

    /// A festival with exact dates.
    public init(
        id: ID, name: String, city: String, region: String? = nil, latitude: Double, longitude: Double,
        startDate: Date, endDate: Date, website: URL? = nil, description: String? = nil,
        imageURL: URL? = nil, imageCredit: String? = nil, genres: [String] = [],
        pageURL: URL? = nil, ticketURL: URL? = nil, partner: PartnerExtras? = nil
    ) {
        self.init(
            id: id, name: name, city: city, region: region, latitude: latitude, longitude: longitude,
            timing: .dates(start: startDate, end: endDate), website: website, description: description,
            imageURL: imageURL, imageCredit: imageCredit, genres: genres, pageURL: pageURL, ticketURL: ticketURL,
            partner: partner)
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, city, region, latitude, longitude, website, description
        case imageURL, imageCredit, genres, pageURL, ticketURL, partner
    }

    /// Data published before the image, genre and link fields still decodes.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try values.decode(ID.self, forKey: .id), name: try values.decode(String.self, forKey: .name),
            city: try values.decode(String.self, forKey: .city),
            region: try values.decodeIfPresent(String.self, forKey: .region),
            latitude: try values.decode(Double.self, forKey: .latitude),
            longitude: try values.decode(Double.self, forKey: .longitude),
            timing: try FestivalTiming(from: decoder),
            website: try values.decodeIfPresent(URL.self, forKey: .website),
            description: try values.decodeIfPresent(String.self, forKey: .description),
            imageURL: try values.decodeIfPresent(URL.self, forKey: .imageURL),
            imageCredit: try values.decodeIfPresent(String.self, forKey: .imageCredit),
            genres: try values.decodeIfPresent([String].self, forKey: .genres) ?? [],
            pageURL: try values.decodeIfPresent(URL.self, forKey: .pageURL),
            ticketURL: try values.decodeIfPresent(URL.self, forKey: .ticketURL),
            partner: try values.decodeIfPresent(PartnerExtras.self, forKey: .partner)
        )
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(name, forKey: .name)
        try values.encode(city, forKey: .city)
        try values.encodeIfPresent(region, forKey: .region)
        try values.encode(latitude, forKey: .latitude)
        try values.encode(longitude, forKey: .longitude)
        try timing.encode(to: encoder)
        try values.encodeIfPresent(website, forKey: .website)
        try values.encodeIfPresent(description, forKey: .description)
        try values.encodeIfPresent(imageURL, forKey: .imageURL)
        try values.encodeIfPresent(imageCredit, forKey: .imageCredit)
        try values.encode(genres, forKey: .genres)
        try values.encodeIfPresent(pageURL, forKey: .pageURL)
        try values.encodeIfPresent(ticketURL, forKey: .ticketURL)
        try values.encodeIfPresent(partner, forKey: .partner)
    }
}

public struct Stage: Sendable, Codable, Hashable, Identifiable {
    public typealias ID = String

    public let id: ID
    public let festivalId: Festival.ID
    public let name: String

    public init(id: ID, festivalId: Festival.ID, name: String) {
        self.id = id
        self.festivalId = festivalId
        self.name = name
    }
}

public struct Artist: Sendable, Codable, Hashable, Identifiable {
    public typealias ID = String

    public let id: ID
    public let name: String
    public let photo: ArtistPhoto?
    /// The site's bio (its own text), when it has one.
    public let bio: String?

    public init(id: ID, name: String, photo: ArtistPhoto? = nil, bio: String? = nil) {
        self.id = id
        self.name = name
        self.photo = photo
        self.bio = bio
    }

    /// The site's `/artiste/<slug>/` slug is not the app's id: both sides are compared on the name with case,
    /// accents and punctuation removed ("À L'Aube" is `a-laube` there, `a-l-aube` here).
    public func matches(siteSlug: String) -> Bool {
        let slug = Self.letters(siteSlug)
        return !slug.isEmpty && slug == Self.letters(name)
    }

    private static func letters(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .filter { $0.isLetter || $0.isNumber }
    }
}

public struct Performance: Sendable, Codable, Hashable, Identifiable {
    public typealias ID = String

    public let id: ID
    public let festivalId: Festival.ID
    public let stageId: Stage.ID
    public let artistId: Artist.ID
    public let start: Date
    public let end: Date

    public init(
        id: ID, festivalId: Festival.ID, stageId: Stage.ID, artistId: Artist.ID, start: Date, end: Date
    ) {
        self.id = id
        self.festivalId = festivalId
        self.stageId = stageId
        self.artistId = artistId
        self.start = start
        self.end = end
    }
}

/// One "Infos pratiques" entry (shuttles, camping, forbidden items...).
public struct PracticalInfo: Sendable, Codable, Hashable {
    public let title: String
    public let text: String

    public init(title: String, text: String) {
        self.title = title
        self.text = text
    }
}

public struct FestivalDetail: Sendable, Codable, Hashable {
    public let festival: Festival
    public let stages: [Stage]
    public let performances: [Performance]
    /// The "À propos" text.
    public let summary: String?
    public let practicalInfo: [PracticalInfo]

    public init(
        festival: Festival, stages: [Stage], performances: [Performance],
        summary: String? = nil, practicalInfo: [PracticalInfo] = []
    ) {
        self.festival = festival
        self.stages = stages
        self.performances = performances
        self.summary = summary
        self.practicalInfo = practicalInfo
    }

    private enum CodingKeys: String, CodingKey {
        case festival, stages, performances, summary, practicalInfo
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            festival: try values.decode(Festival.self, forKey: .festival),
            stages: try values.decode([Stage].self, forKey: .stages),
            performances: try values.decode([Performance].self, forKey: .performances),
            summary: try values.decodeIfPresent(String.self, forKey: .summary),
            practicalInfo: try values.decodeIfPresent([PracticalInfo].self, forKey: .practicalInfo) ?? []
        )
    }
}

public struct Lineup: Sendable, Codable, Hashable {
    public let festivalId: Festival.ID
    public let announcedOn: Date
    public let artistIds: [Artist.ID]

    public init(festivalId: Festival.ID, announcedOn: Date, artistIds: [Artist.ID]) {
        self.festivalId = festivalId
        self.announcedOn = announcedOn
        self.artistIds = artistIds
    }
}

public struct Article: Sendable, Codable, Hashable, Identifiable {
    public typealias ID = String

    /// An editorial section of the site ("Actu", "Live report"...). Open set: the site adds sections.
    public struct Category: Sendable, Hashable, RawRepresentable, Codable {
        public let rawValue: String

        public init(rawValue: String) { self.rawValue = rawValue }

        public init(from decoder: any Decoder) throws {
            rawValue = try decoder.singleValueContainer().decode(String.self)
        }

        public func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }

        public static let actu = Category(rawValue: "Actu")
        public static let liveReport = Category(rawValue: "Live report")
        public static let programmation = Category(rawValue: "Programmation")
        public static let interview = Category(rawValue: "Interview")
        public static let guide = Category(rawValue: "Guide")
        public static let decryptage = Category(rawValue: "Décryptage")
        public static let chronique = Category(rawValue: "Chronique")

        /// The sections the app knows, in the order of the Articles screen.
        public static let known: [Category] = [
            .liveReport, .programmation, .interview, .actu, .guide, .decryptage, .chronique
        ]

        /// The section of `/category/<slug>/` on the site; nil for a slug the app does not know.
        public init?(siteSlug: String) {
            switch siteSlug {
            case "reports": self = .liveReport
            case "programmation": self = .programmation
            case "interview": self = .interview
            case "actu": self = .actu
            case "guide": self = .guide
            case "decryptage": self = .decryptage
            case "chronique": self = .chronique
            default: return nil
            }
        }

        /// The `/category/<slug>/` of the section on the site: the other way round of `init?(siteSlug:)`; nil for
        /// a section the app does not know.
        public var siteSlug: String? {
            let slugs: [Category: String] = [
                .liveReport: "reports", .programmation: "programmation", .interview: "interview", .actu: "actu",
                .guide: "guide", .decryptage: "decryptage", .chronique: "chronique"
            ]
            return slugs[self]
        }
    }

    public let id: ID
    public let title: String
    public let link: URL
    public let category: Category
    public let author: String
    public let publishedAt: Date
    public let imageURL: URL?
    /// Plain text, at most 200 characters.
    public let excerpt: String
    /// Paragraphs of plain text.
    public let body: [String]
    public let isSponsored: Bool

    public init(
        id: ID, title: String, link: URL, category: Category, author: String, publishedAt: Date, imageURL: URL?,
        excerpt: String = "", body: [String] = [], isSponsored: Bool = false
    ) {
        self.id = id
        self.title = title
        self.link = link
        self.category = category
        self.author = author
        self.publishedAt = publishedAt
        self.imageURL = imageURL
        self.excerpt = excerpt
        self.body = body
        self.isSponsored = isSponsored
    }

    // The bundled demo JSON has no excerpt, body or sponsored flag.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try values.decode(ID.self, forKey: .id), title: try values.decode(String.self, forKey: .title),
            link: try values.decode(URL.self, forKey: .link),
            category: try values.decode(Category.self, forKey: .category),
            author: try values.decode(String.self, forKey: .author),
            publishedAt: try values.decode(Date.self, forKey: .publishedAt),
            imageURL: try values.decodeIfPresent(URL.self, forKey: .imageURL),
            excerpt: try values.decodeIfPresent(String.self, forKey: .excerpt) ?? "",
            body: try values.decodeIfPresent([String].self, forKey: .body) ?? [],
            isSponsored: try values.decodeIfPresent(Bool.self, forKey: .isSponsored) ?? false
        )
    }
}

extension Festival {
    /// The site's `/festival/<slug>/` slug is the one WordPress gave the page, not always the app's id
    /// (`vieilles-charrues` is `les-vieilles-charrues` there): a festival is found from either.
    public func matches(siteSlug: String) -> Bool {
        guard !siteSlug.isEmpty else { return false }
        if siteSlug == id { return true }
        guard let pageURL, case .festival(let slug) = SiteLink(url: pageURL) else { return false }
        return slug == siteSlug
    }
}
