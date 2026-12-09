import Foundation

public struct Festival: Sendable, Codable, Hashable, Identifiable {
    public typealias ID = String

    public let id: ID
    public let name: String
    public let city: String
    /// French region, e.g. "Bretagne"; nil when the data does not give it.
    public let region: String?
    public let latitude: Double
    public let longitude: Double
    public let startDate: Date
    public let endDate: Date
    public let website: URL
    public let description: String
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

    public init(
        id: ID, name: String, city: String, region: String? = nil, latitude: Double, longitude: Double,
        startDate: Date, endDate: Date, website: URL, description: String,
        imageURL: URL? = nil, imageCredit: String? = nil, genres: [String] = [],
        pageURL: URL? = nil, ticketURL: URL? = nil, partner: PartnerExtras? = nil
    ) {
        self.id = id
        self.name = name
        self.city = city
        self.region = region
        self.latitude = latitude
        self.longitude = longitude
        self.startDate = startDate
        self.endDate = endDate
        self.website = website
        self.description = description
        self.imageURL = imageURL
        self.imageCredit = imageCredit
        self.genres = genres
        self.pageURL = pageURL
        self.ticketURL = ticketURL
        self.partner = partner
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, city, region, latitude, longitude, startDate, endDate, website, description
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
            startDate: try values.decode(Date.self, forKey: .startDate),
            endDate: try values.decode(Date.self, forKey: .endDate),
            website: try values.decode(URL.self, forKey: .website),
            description: try values.decode(String.self, forKey: .description),
            imageURL: try values.decodeIfPresent(URL.self, forKey: .imageURL),
            imageCredit: try values.decodeIfPresent(String.self, forKey: .imageCredit),
            genres: try values.decodeIfPresent([String].self, forKey: .genres) ?? [],
            pageURL: try values.decodeIfPresent(URL.self, forKey: .pageURL),
            ticketURL: try values.decodeIfPresent(URL.self, forKey: .ticketURL),
            partner: try values.decodeIfPresent(PartnerExtras.self, forKey: .partner)
        )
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
