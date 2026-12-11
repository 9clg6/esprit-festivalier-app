import Foundation

/// A « jeu concours » of a partner festival (STORY-046, FR-022). Free to enter: no price anywhere.
public struct Contest: Sendable, Codable, Hashable, Identifiable {
    public let id: String
    public let festivalId: Festival.ID
    public let prizeTitle: String
    public let prizeImageURL: URL?
    public let endDate: Date
    public let resultDate: Date
    /// The règlement, readable before participating.
    public let rules: String
    /// Entries a premium account gets on top of the free one; set per contest.
    public let premiumExtraEntries: Int
    /// A paragraph describing the prize.
    public let prizeDetails: String
    /// « Ce que tu gagnes »: one short line per item.
    public let gains: [String]

    public init(
        id: String, festivalId: Festival.ID, prizeTitle: String, prizeImageURL: URL?, endDate: Date,
        resultDate: Date, rules: String, premiumExtraEntries: Int, prizeDetails: String = "", gains: [String] = []
    ) {
        self.id = id
        self.festivalId = festivalId
        self.prizeTitle = prizeTitle
        self.prizeImageURL = prizeImageURL
        self.endDate = endDate
        self.resultDate = resultDate
        self.rules = rules
        self.premiumExtraEntries = premiumExtraEntries
        self.prizeDetails = prizeDetails
        self.gains = gains
    }

    // Older snapshots have neither `prizeDetails` nor `gains`.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try values.decode(String.self, forKey: .id),
            festivalId: try values.decode(String.self, forKey: .festivalId),
            prizeTitle: try values.decode(String.self, forKey: .prizeTitle),
            prizeImageURL: try values.decodeIfPresent(URL.self, forKey: .prizeImageURL),
            endDate: try values.decode(Date.self, forKey: .endDate),
            resultDate: try values.decode(Date.self, forKey: .resultDate),
            rules: try values.decode(String.self, forKey: .rules),
            premiumExtraEntries: try values.decode(Int.self, forKey: .premiumExtraEntries),
            prizeDetails: try values.decodeIfPresent(String.self, forKey: .prizeDetails) ?? "",
            gains: try values.decodeIfPresent([String].self, forKey: .gains) ?? [])
    }

    /// Open until the end of its end day, on `calendar`.
    public func isOpen(at now: Date, calendar: Calendar) -> Bool {
        guard let closing = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: endDate)) else {
            return false
        }
        return now < closing
    }

    /// « Plus que 12 jours », « Plus que 1 jour », « Dernier jour » (the end day); nil once over.
    public func countdownText(now: Date, calendar: Calendar) -> String? {
        guard isOpen(at: now, calendar: calendar) else { return nil }
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: endDate)).day ?? 0
        if days <= 0 { return "Dernier jour" }
        return "Plus que \(days) \(days == 1 ? "jour" : "jours")"
    }

    public func entries(isPremium: Bool) -> Int { isPremium ? 1 + premiumExtraEntries : 1 }

    /// « +2 entrées »; nil when premium gets nothing more.
    public var premiumBonusText: String? {
        premiumExtraEntries > 0 ? "+\(premiumExtraEntries) \(premiumExtraEntries == 1 ? "entrée" : "entrées")" : nil
    }

    /// « Jusqu'au 1 juin ».
    public func endText(calendar: Calendar) -> String { "Jusqu'au \(Self.day(endDate, calendar))" }

    /// « Tirage au sort le 2 juillet ».
    public func drawText(calendar: Calendar) -> String { "Tirage au sort le \(Self.day(resultDate, calendar))" }

    /// « Tu participes · résultat le 2 juin ».
    public func participationText(calendar: Calendar) -> String {
        "Tu participes · résultat le \(Self.day(resultDate, calendar))"
    }

    /// What the contest screen offers this account.
    public func action(
        session: AuthSession?, participation: ContestParticipation?, now: Date, calendar: Calendar
    ) -> ContestAction {
        if participation != nil { return .participating }
        if !isOpen(at: now, calendar: calendar) { return .ended }
        return session == nil ? .signInToParticipate : .participate
    }

    private static func day(_ date: Date, _ calendar: Calendar) -> String {
        let format = DateFormatter()
        format.calendar = calendar
        format.timeZone = calendar.timeZone
        format.locale = calendar.locale ?? Locale(identifier: "fr_FR")
        format.setLocalizedDateFormatFromTemplate("dMMMM")
        return format.string(from: date)
    }
}

/// One account's entry in one contest, kept on the device until the server (STORY-047 draws).
public struct ContestParticipation: Sendable, Codable, Hashable {
    public let contestId: Contest.ID
    public let accountId: String
    public let entries: Int
    /// « Recevoir les nouvelles du festival »: off by default, never required.
    public let festivalOptIn: Bool
    public let createdAt: Date

    public init(contestId: Contest.ID, accountId: String, entries: Int, festivalOptIn: Bool, createdAt: Date) {
        self.contestId = contestId
        self.accountId = accountId
        self.entries = entries
        self.festivalOptIn = festivalOptIn
        self.createdAt = createdAt
    }
}

public enum ContestAction: Sendable, Equatable {
    case signInToParticipate, participate, participating, ended
}

public enum ContestList {
    /// The contests still open, ending soonest first.
    public static func open(_ contests: [Contest], now: Date, calendar: Calendar) -> [Contest] {
        contests.filter { $0.isOpen(at: now, calendar: calendar) }.sorted { $0.endDate < $1.endDate }
    }
}

public protocol ContestSource: Sendable {
    func contests() async throws -> [Contest]
}
