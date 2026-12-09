import Foundation
import Testing
import EFDomain
import EFData

// STORY-096, the real source: the artist's bio is the JSON-LD `MusicGroup.description` of the site's page
// https://esprit-festivalier.fr/artiste/<slug>/ (written by the site's editors). Same REAL fixtures as STORY-095
// (iron-maiden and bring-me-the-horizon have a description, gregailh has none).
// Assumed API, one fetch for photo and bio (the 095 source already reads that page):
//   EFDomain: struct ArtistProfile: Sendable, Codable, Hashable { photo: ArtistPhoto?; bio: String?; init(photo: = nil, bio: = nil) }
//   EFData:   SitePageArtistPhotoSource.profile(for: Artist.ID) async throws -> ArtistProfile?
//             (same loader, same errors, same slug guard as `photo(for:)`, which stays and gives `profile?.photo`).
// Decisions: HTML entities decoded, whitespace trimmed, paragraphs (« \n\n ») kept, empty or missing -> bio nil.
// A bio never depends on the photo and the photo never depends on the bio. 404 -> nil profile.

private func source(serving data: Data, status: Int = 200) -> SitePageArtistPhotoSource {
    SitePageArtistPhotoSource(load: { url in served(data, at: url, status: status) })
}

private func html(description: String?) -> Data {
    let field = description.map { ",\"description\":\"\($0)\"" } ?? ""
    return Data("""
    <!doctype html><html lang="fr"><head><title>Test</title>\
    <script type="application/ld+json">{"@context":"https://schema.org","@type":"MusicGroup","name":"Test"\(field)}</script>\
    </head><body><main id="main"><h1>Test</h1></main></body></html>
    """.utf8)
}

private let ironMaidenBio = """
Iron Maiden naît à Leyton, dans l'est de Londres, à la fin de 1975, sous l'impulsion du bassiste Steve Harris, bientôt rejoint par le guitariste Dave Murray. Pionnier de la new wave of British heavy metal, le groupe se fait connaître en écumant les clubs britanniques, puis grâce à une démo, Soundhouse Tapes, qui s'arrache en quelques jours. Son nom renvoie à la vierge de fer, instrument de torture.

L'arrivée du chanteur Bruce Dickinson en 1981 ouvre la voie au succès international, avec The Number of the Beast en 1982, puis Piece of Mind, Powerslave et Live After Death. Des titres comme The Trooper, Run to the Hills ou Fear of the Dark sont devenus des classiques. Le groupe revendique plus de 180 millions d'albums vendus.
"""

@Suite struct SitePageArtistBioTests {
    @Test func theRealIronMaidenPageGivesItsBioWithItsParagraphs() async throws {
        let profile = try #require(try await source(serving: ArticlePage.fixture("artist-page-iron-maiden.html")).profile(for: "iron-maiden"))
        #expect(profile.bio == ironMaidenBio.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    @Test func theSamePageStillGivesThePhoto() async throws {
        let profile = try #require(try await source(serving: ArticlePage.fixture("artist-page-iron-maiden.html")).profile(for: "iron-maiden"))
        #expect(profile.photo?.credit == "Photo : Anne Varak · CC BY 2.0 · Wikimedia Commons")
    }

    @Test func anotherRealPageGivesItsOwnBio() async throws {
        let profile = try #require(
            try await source(serving: ArticlePage.fixture("artist-page-bring-me-the-horizon.html")).profile(for: "bring-me-the-horizon"))
        let bio = try #require(profile.bio)
        #expect(bio.hasPrefix("Bring Me the Horizon est un groupe britannique originaire de Sheffield"))
        #expect(bio.hasSuffix("accueille notamment Dani Filth et Grimes."))
    }

    @Test func theRealPageOfAnArtistWithoutDescriptionHasNoBio() async throws {
        let profile = try await source(serving: ArticlePage.fixture("artist-page-gregailh.html")).profile(for: "gregailh")
        #expect(profile?.bio == nil)
    }

    @Test func htmlEntitiesAreDecoded() async throws {
        let data = html(description: "Les Dropkick Murphys &amp; l&#39;&eacute;t&#233; &quot;celtique&quot;")
        #expect(try await source(serving: data).profile(for: "test")?.bio == "Les Dropkick Murphys & l'été \"celtique\"")
    }

    @Test func jsonEscapesAreDecodedToo() async throws {
        let data = html(description: "Premier \\u00e9tat.\\n\\nSecond paragraphe.")
        #expect(try await source(serving: data).profile(for: "test")?.bio == "Premier état.\n\nSecond paragraphe.")
    }

    @Test func surroundingWhitespaceIsTrimmed() async throws {
        let data = html(description: "  \\n Un groupe.  \\n\\n ")
        #expect(try await source(serving: data).profile(for: "test")?.bio == "Un groupe.")
    }

    @Test(arguments: ["", "   ", " \\n\\n "])
    func anEmptyDescriptionIsNoBio(_ description: String) async throws {
        #expect(try await source(serving: html(description: description)).profile(for: "test")?.bio == nil)
    }

    @Test func aMissingDescriptionIsNoBio() async throws {
        #expect(try await source(serving: html(description: nil)).profile(for: "test")?.bio == nil)
    }

    @Test func aBioWithoutPhotoIsKept() async throws {
        let profile = try #require(try await source(serving: html(description: "Un groupe.")).profile(for: "test"))
        #expect(profile.bio == "Un groupe.")
        #expect(profile.photo == nil)
    }

    @Test func anArtistTheSiteDoesNotKnowHasNoProfile() async throws {
        #expect(try await source(serving: Data(), status: 404).profile(for: "nobody") == nil)
    }

    @Test func aServerErrorIsThrownNotHiddenAsNoBio() async throws {
        await #expect(throws: ArticleContentError.httpStatus(500)) {
            try await source(serving: Data(), status: 500).profile(for: "iron-maiden")
        }
    }

    @Test(arguments: ["", "../author/x", "iron maiden", "Iron-Maiden", "a/b", "x?y=1"])
    func anIdThatIsNotASlugGivesNoProfile(_ id: String) async throws {
        let profile = try? await source(serving: ArticlePage.fixture("artist-page-iron-maiden.html")).profile(for: id)
        #expect(profile == nil)
    }
}
