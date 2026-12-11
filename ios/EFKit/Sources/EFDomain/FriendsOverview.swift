import Foundation

/// One festival where I go with at least one friend: a card of « On y va ensemble ».
public struct TogetherCard: Sendable, Equatable, Identifiable {
    public let festival: Festival
    public let friends: [SocialProfile]
    /// « 3 – 5 juil. ».
    public let dateText: String
    /// « Léa, Noah et toi ».
    public let text: String
    /// The first three friends.
    public let avatarNames: [String]
    public let overflowCount: Int

    public var id: Festival.ID { festival.id }
}

/// One row of « Mes amis (N) ».
public struct FriendSummary: Sendable, Equatable {
    public let friend: SocialProfile
    public let festivalCount: Int
    public let mainGenre: String?
    /// « 2 festivals cet été · Rock / Metal ».
    public let line: String
}

/// The Friends tab, variant B (Clément, 2026-12-11): « On y va ensemble » cards, then one row per friend.
public struct FriendsOverview: Sendable, Equatable {
    public let together: [TogetherCard]
    public let rows: [FriendSummary]

    public var friendsTitle: String { "Mes amis (\(rows.count))" }

    private static let months = [
        "janv.", "févr.", "mars", "avr.", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."
    ]

    /// `festivalIDs`: the festivals each friend goes to, by friend id.
    public init(
        friends: [SocialProfile], festivalIDs: [SocialProfile.ID: [Festival.ID]], myGoing: Set<Festival.ID>,
        catalog: [Festival], now: Date, calendar: Calendar
    ) {
        let byID = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let season = Self.season(now: now, calendar: calendar)
        rows = friends.map { Self.row($0, ids: festivalIDs[$0.id] ?? [], byID: byID, season: season) }
        together = catalog
            .filter { myGoing.contains($0.id) && $0.startDate != nil && !$0.hasEnded(at: now) }
            .sorted(by: Festival.startOrder)
            .compactMap { festival in
                let going = friends.filter { festivalIDs[$0.id]?.contains(festival.id) == true }
                return going.isEmpty ? nil : Self.card(festival, friends: going, calendar: calendar)
            }
    }

    /// 1 June to 1 September (Paris) of the summer containing `now`, or the next one from 1 September on.
    public static func season(now: Date, calendar: Calendar) -> DateInterval {
        let year = calendar.component(.year, from: now)
        let start = calendar.date(from: DateComponents(year: year, month: 6, day: 1))!
        let end = calendar.date(from: DateComponents(year: year, month: 9, day: 1))!
        if now < end { return DateInterval(start: start, end: end) }
        return DateInterval(
            start: calendar.date(from: DateComponents(year: year + 1, month: 6, day: 1))!,
            end: calendar.date(from: DateComponents(year: year + 1, month: 9, day: 1))!)
    }

    private static func card(_ festival: Festival, friends: [SocialProfile], calendar: Calendar) -> TogetherCard {
        let names = friends.map(\.displayName)
        let text = switch names.count {
        case 1: "\(names[0]) et toi"
        case 2: "\(names[0]), \(names[1]) et toi"
        default: "\(names[0]), \(names[1]) et \(names.count - 1) autres"
        }
        return TogetherCard(
            festival: festival, friends: friends,
            dateText: chip(festival.startDate!, festival.endDate!, calendar),
            text: text, avatarNames: Array(names.prefix(3)), overflowCount: max(0, names.count - 3))
    }

    private static func chip(_ start: Date, _ end: Date, _ calendar: Calendar) -> String {
        let first = calendar.dateComponents([.day, .month], from: start)
        let last = calendar.dateComponents([.day, .month], from: end)
        let (startMonth, endMonth) = (months[first.month! - 1], months[last.month! - 1])
        if first == last { return "\(first.day!) \(startMonth)" }
        if first.month == last.month { return "\(first.day!) – \(last.day!) \(endMonth)" }
        return "\(first.day!) \(startMonth) – \(last.day!) \(endMonth)"
    }

    private static func row(
        _ friend: SocialProfile, ids: [Festival.ID], byID: [Festival.ID: Festival], season: DateInterval
    ) -> FriendSummary {
        let counted = Set(ids).compactMap { byID[$0] }.filter { inSeason($0, season) }.sorted(by: Festival.startOrder)
        let genres = counted.compactMap(\.genres.first)
        let mainGenre = genres.max { lhs, rhs in
            let (left, right) = (genres.filter { $0 == lhs }.count, genres.filter { $0 == rhs }.count)
            // On a tie the genre met first is the larger one.
            return left != right ? left < right : genres.firstIndex(of: lhs)! > genres.firstIndex(of: rhs)!
        }
        let line = counted.isEmpty
            ? "Aucun festival pour l'instant"
            : "\(counted.count) festival\(counted.count > 1 ? "s" : "") cet été" + (mainGenre.map { " · \($0)" } ?? "")
        return FriendSummary(friend: friend, festivalCount: counted.count, mainGenre: mainGenre, line: line)
    }

    private static func inSeason(_ festival: Festival, _ season: DateInterval) -> Bool {
        switch festival.timing {
        case .dates(let start, let end): start < season.end && end > season.start
        case .period(let period): period == .saison
        }
    }
}
