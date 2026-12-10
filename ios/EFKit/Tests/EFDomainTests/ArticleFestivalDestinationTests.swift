import Foundation
import Testing
import EFDomain

// TestFlight feedback 2026-12-10: an article that announces a lineup ("Bobital 2027 : les premiers noms…") must
// lead clearly to the festival in the app. The card at the end of the article says "Voir la programmation" when
// the app has a lineup for the festival, "Voir le festival" when it only knows the festival, and opens the
// site page (as the old "· Bobital ↗" link did) when the app does not know the festival.
// The slug is the one of the site's `/festival/<slug>/` link, resolved like `Festival.matches(siteSlug:)`.
//
// Assumed API (EFDomain, new):
//   enum ArticleFestival { enum Destination: Sendable, Equatable { case lineup(Festival), festival(Festival), site }
//     static func destination(for ref: FestivalRef, festivals: [Festival], lineups: [Lineup]) -> Destination }
// A festival "has a lineup" when a `Lineup` of its id lists at least one artist.

private func festival(id: String, page: String? = nil) -> Festival {
    Festival(
        id: id, name: id.capitalized, city: "Rennes", latitude: 48.11, longitude: -1.68,
        startDate: Date(timeIntervalSince1970: 1_800_000_000), endDate: Date(timeIntervalSince1970: 1_800_200_000),
        website: URL(string: "https://example.org")!, description: "",
        pageURL: page.flatMap(URL.init(string:)))
}

private func lineup(_ id: String, artists: [String] = ["a1", "a2"]) -> Lineup {
    Lineup(festivalId: id, announcedOn: Date(timeIntervalSince1970: 1_790_000_000), artistIds: artists)
}

private func destination(_ slug: String, _ festivals: [Festival], _ lineups: [Lineup]) -> ArticleFestival.Destination {
    ArticleFestival.destination(for: FestivalRef(slug: slug, name: "Bobital"), festivals: festivals, lineups: lineups)
}

@Suite struct ArticleFestivalDestinationTests {
    private let bobital = festival(id: "bobital")

    @Test func aFestivalWithALineupOpensItsLineup() {
        #expect(destination("bobital", [bobital], [lineup("bobital")]) == .lineup(bobital))
    }

    @Test func aFestivalWithoutLineupOpensItsSheet() {
        #expect(destination("bobital", [bobital], [lineup("hellfest")]) == .festival(bobital))
        #expect(destination("bobital", [bobital], []) == .festival(bobital))
    }

    @Test func aLineupWithNoArtistIsNoLineup() {
        #expect(destination("bobital", [bobital], [lineup("bobital", artists: [])]) == .festival(bobital))
    }

    @Test func aFestivalUnknownToTheAppOpensTheSitePage() {
        #expect(destination("bobital", [festival(id: "hellfest")], [lineup("bobital")]) == .site)
        #expect(destination("bobital", [], []) == .site)
    }

    @Test func theSiteSlugIsResolvedLikeMatchesSiteSlug() {
        let charrues = festival(id: "vieilles-charrues", page: "https://esprit-festivalier.fr/festival/les-vieilles-charrues/")
        #expect(destination("les-vieilles-charrues", [charrues], [lineup("vieilles-charrues")]) == .lineup(charrues))
    }

    @Test func anEmptySlugOpensTheSitePage() {
        #expect(destination("", [bobital], [lineup("bobital")]) == .site)
    }
}
