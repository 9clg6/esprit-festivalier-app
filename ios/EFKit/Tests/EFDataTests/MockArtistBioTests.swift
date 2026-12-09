import Foundation
import Testing
import EFDomain
import EFData

// STORY-096, the demo side: `MockArtistSource` fills `Artist.bio` (the artist page reads the artist itself, like
// the photo). Assumed API (EFDomain): `Artist.bio: String?`, `Artist.init(id:name:photo: = nil, bio: = nil)`.
// Demo data (decision): iron-maiden and bring-me-the-horizon carry the site's own bio, word for word what the real
// pages give (same text as the saved fixtures); limp-bizkit has none.

private func siteBio(_ id: String, fixture: String) async throws -> String? {
    let data = try ArticlePage.fixture(fixture)
    return try await SitePageArtistPhotoSource(load: { url in served(data, at: url) }).profile(for: id)?.bio
}

@Suite struct MockArtistBioTests {
    private func artist(_ id: String) async throws -> Artist? {
        try await MockArtistSource().artists(ids: [id]).first
    }

    @Test func ironMaidenCarriesTheSitesBio() async throws {
        let expected = try #require(try await siteBio("iron-maiden", fixture: "artist-page-iron-maiden.html"))
        #expect(try await artist("iron-maiden")?.bio == expected)
    }

    @Test func bringMeTheHorizonCarriesTheSitesBio() async throws {
        let expected = try #require(try await siteBio("bring-me-the-horizon", fixture: "artist-page-bring-me-the-horizon.html"))
        #expect(try await artist("bring-me-the-horizon")?.bio == expected)
    }

    @Test func limpBizkitHasNoBio() async throws {
        let limp = try #require(try await artist("limp-bizkit"))
        #expect(limp.bio == nil)
    }

    @Test func aNewArtistHasNoBioByDefault() {
        #expect(Artist(id: "x", name: "X").bio == nil)
        #expect(Artist(id: "x", name: "X", bio: "Un groupe.").bio == "Un groupe.")
    }

    @Test func theBioSurvivesEncoding() throws {
        let artist = Artist(id: "x", name: "X", bio: "Un groupe.")
        let back = try JSONDecoder().decode(Artist.self, from: JSONEncoder().encode(artist))
        #expect(back.bio == "Un groupe.")
    }
}
