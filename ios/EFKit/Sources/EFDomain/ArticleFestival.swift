import Foundation

/// Where the festival card at the end of an article leads (TestFlight feedback 2026-12-10).
public enum ArticleFestival {
    public enum Destination: Sendable, Equatable { case lineup(Festival), festival(Festival), site }

    /// The festival the article's `/festival/<slug>/` link names: its lineup when the app has one with artists,
    /// its sheet when it only knows the festival, the site page otherwise.
    public static func destination(for ref: FestivalRef, festivals: [Festival], lineups: [Lineup]) -> Destination {
        guard let festival = festivals.first(where: { $0.matches(siteSlug: ref.slug) }) else { return .site }
        let hasLineup = lineups.contains { $0.festivalId == festival.id && !$0.artistIds.isEmpty }
        return hasLineup ? .lineup(festival) : .festival(festival)
    }
}
