import Testing
import EFDomain
import EFData

// STORY-056, FR-028: every artist of the demo catalogue opens E8 from its site slug, and one slug never
// opens two artists. Uses `Artist.matches(siteSlug:)` (ArtistSiteSlugTests).

@Suite struct ArtistDemoSlugTests {
    private func demoArtists() async throws -> [Artist] {
        let ids = try await MockLineupSource().lineups().flatMap(\.artistIds)
        let artists = try await MockArtistSource().artists(ids: ids)
        try #require(artists.count > 5, "the demo has too few artists")
        return artists
    }

    @Test func everyDemoArtistIsFoundFromItsOwnId() async throws {
        let artists = try await demoArtists()

        for artist in artists {
            #expect(artists.contains { $0.matches(siteSlug: artist.id) }, "\(artist.id) is not found")
        }
    }

    @Test func aSlugOpensOneArtistAtMost() async throws {
        let artists = try await demoArtists()

        for artist in artists {
            #expect(artists.filter { $0.matches(siteSlug: artist.id) }.count == 1, "\(artist.id) is ambiguous")
        }
    }

    @Test func anArtistOutsideTheCatalogueIsNotFound() async throws {
        let artists = try await demoArtists()

        #expect(!artists.contains { $0.matches(siteSlug: "artiste-qui-n-existe-pas") })
    }
}
