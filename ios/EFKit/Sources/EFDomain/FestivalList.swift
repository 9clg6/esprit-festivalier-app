import Foundation

/// One month of the festival list: the title is "JUIN 2027".
public struct FestivalListSection: Sendable, Hashable, Identifiable {
    public var id: String { title }
    public let title: String
    public let festivals: [Festival]
}

public enum FestivalList {
    /// Upcoming festivals (not ended before `now`), sorted by start then name, one section per start month.
    public static func sections(from festivals: [Festival], now: Date, calendar: Calendar) -> [FestivalListSection] {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = calendar.locale
        formatter.dateFormat = "LLLL yyyy"

        let upcoming = festivals
            .filter { !$0.hasEnded(at: now) }
            .sorted(by: Festival.startOrder)
        // Sorted by start, so festivals of one month (or one period) are adjacent.
        // Titles and groups live in separate arrays: appending to a group inside an array of structs would copy it.
        var titles: [String] = []
        var groups: [[Festival]] = []
        for festival in upcoming {
            let title: String
            switch festival.timing {
            case .dates(let start, _): title = formatter.string(from: start).uppercased(with: calendar.locale)
            case .period(let period): title = period.label.uppercased(with: calendar.locale)
            }
            if titles.last == title {
                groups[groups.count - 1].append(festival)
            } else {
                titles.append(title)
                groups.append([festival])
            }
        }
        return zip(titles, groups).map { FestivalListSection(title: $0, festivals: $1) }
    }

    /// The partners not ended before `now`, soonest start first then name: the « À la une · Partenaires » cards.
    public static func partners(from festivals: [Festival], now: Date) -> [Festival] {
        festivals
            .filter { $0.isPartner && !$0.hasEnded(at: now) }
            .sorted(by: Festival.startOrder)
    }
}
