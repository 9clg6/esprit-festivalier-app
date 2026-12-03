import Testing
import EFDomain
import EFData

// STORY-056, FR-028: the artist slugs the fixture pages really link (`/artiste/<slug>/`), against the demo
// catalogue as it is. Orelsan and Vald are in it and open E8; Kneecap and Christophe Maé are not, so their
// links keep the Safari sheet.

@Suite struct ArtistFixtureSlugsTests {
    private func demoArtists() async throws -> [Artist] {
        let ids = try await MockLineupSource().lineups().flatMap(\.artistIds)
        return try await MockArtistSource().artists(ids: ids)
    }

    @Test(arguments: [("orelsan", "Orelsan"), ("vald", "Vald")])
    func aFixtureArtistOfTheCatalogueIsFound(_ slug: String, _ name: String) async throws {
        let found = try await demoArtists().filter { $0.matches(siteSlug: slug) }

        #expect(found.map(\.name) == [name])
    }

    @Test(arguments: ["kneecap", "christophe-mae"])
    func aFixtureArtistOutsideTheCatalogueIsNotFound(_ slug: String) async throws {
        let found = try await demoArtists().filter { $0.matches(siteSlug: slug) }

        #expect(found.isEmpty)
    }
}
