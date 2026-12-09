import Foundation
import Testing
import EFDomain
import EFData

// STORY-095, the real source: the site's own artist page https://esprit-festivalier.fr/artiste/<slug>/ (it
// rehosts the Wikimedia Commons photo and writes the credit). Fixtures are REAL pages saved on 2026-12-09:
//   Fixtures/artist-page-iron-maiden.html          https://esprit-festivalier.fr/artiste/iron-maiden/
//   Fixtures/artist-page-bring-me-the-horizon.html https://esprit-festivalier.fr/artiste/bring-me-the-horizon/
//   Fixtures/artist-page-gregailh.html             https://esprit-festivalier.fr/artiste/gregailh/  (MusicGroup, no image, no credit)
// What the page holds: JSON-LD `MusicGroup.image` = [16x9, 4x3, 1x1 variants of the rehosted photo, `?w=1200&r=…`]
// and `<p class="artist-credit"><a href="<Commons file page>">Photo : … · Wikimedia Commons</a></p>`.
// Assumed API (EFData), same loader and errors as SitePageAuthorSource:
//   struct SitePageArtistPhotoSource: ArtistPhotoSource {
//       init(load: @escaping @Sendable (URL) async throws -> (Data, URLResponse) = SitePageArticleContentSource.loadFromSite)
//       func photo(for artistId: Artist.ID) async throws -> ArtistPhoto?   // asks /artiste/<id>/
//   }
// Decisions: the photo is the 1x1 variant (avatars are round); no image OR no credit -> nil (a photo is never shown
// without its credit); HTTP 404 -> nil (the site does not know the artist: initials); another status or a network
// error is thrown; the id is a slug (a-z, 0-9, "-"), anything else is never requested.

private func page(_ name: String) throws -> Data { try ArticlePage.fixture(name) }

private func source(serving data: Data, status: Int = 200, log: URLLog = URLLog()) -> SitePageArtistPhotoSource {
    SitePageArtistPhotoSource(load: { url in
        await log.add(url)
        return served(data, at: url, status: status)
    })
}

private actor URLLog {
    private(set) var urls: [URL] = []
    func add(_ url: URL) { urls.append(url) }
}

private func html(jsonLD: String = "", credit: String = "") -> Data {
    Data("""
    <!doctype html><html lang="fr"><head><title>Test</title>\(jsonLD)</head><body><main id="main"><h1>Test</h1>\(credit)</main></body></html>
    """.utf8)
}

private let imageLD = """
<script type="application/ld+json">{"@context":"https://schema.org","@type":"MusicGroup","name":"Test","image":["https://esprit-festivalier.fr/media/2026/10/artiste-test-aaaa1111.jpg?w=1200&r=16x9","https://esprit-festivalier.fr/media/2026/10/artiste-test-aaaa1111.jpg?w=1200&r=1x1"]}</script>
"""
private let creditHTML = """
<p class="artist-credit"><a href="https://commons.wikimedia.org/wiki/File:Test.jpg" target="_blank" rel="noopener">Photo : Jane Doe · CC0 · Wikimedia Commons</a></p>
"""

@Suite struct SitePageArtistPhotoSourceTests {
    @Test func theRealIronMaidenPageGivesItsSquarePhotoAndItsCredit() async throws {
        let photo = try #require(try await source(serving: page("artist-page-iron-maiden.html")).photo(for: "iron-maiden"))
        #expect(photo.imageURL == URL(string: "https://esprit-festivalier.fr/media/2026/10/artiste-iron-maiden-c76a58a2.jpg?w=1200&r=1x1"))
        #expect(photo.credit == "Photo : Anne Varak · CC BY 2.0 · Wikimedia Commons")
        #expect(photo.creditURL == URL(string: "https://commons.wikimedia.org/wiki/File:Iron_Maiden_Irvine_2008.jpg"))
    }

    @Test func anotherRealPageGivesItsOwnPhotoAndCredit() async throws {
        let photo = try #require(
            try await source(serving: page("artist-page-bring-me-the-horizon.html")).photo(for: "bring-me-the-horizon"))
        #expect(photo.credit == "Photo : Birgit Fostervold · CC BY-SA 4.0 · Wikimedia Commons")
        #expect(photo.creditURL.absoluteString == "https://commons.wikimedia.org/wiki/File:Bring_Me_The_Horizon_Tons_of_Rock_2026_02.jpg")
        #expect(photo.imageURL.absoluteString.contains("r=1x1"))
        #expect(photo.imageURL.host == "esprit-festivalier.fr")
    }

    @Test func theRealPageOfAnArtistWithoutPhotoGivesNil() async throws {
        #expect(try await source(serving: page("artist-page-gregailh.html")).photo(for: "gregailh") == nil)
    }

    @Test func aPhotoWithoutCreditIsNotShown() async throws {
        #expect(try await source(serving: html(jsonLD: imageLD)).photo(for: "test") == nil)
    }

    @Test func aCreditWithoutPhotoGivesNil() async throws {
        #expect(try await source(serving: html(credit: creditHTML)).photo(for: "test") == nil)
    }

    @Test func aSyntheticPageGivesTheSquareVariantAndTheCredit() async throws {
        let photo = try #require(try await source(serving: html(jsonLD: imageLD, credit: creditHTML)).photo(for: "test"))
        #expect(photo.imageURL.absoluteString == "https://esprit-festivalier.fr/media/2026/10/artiste-test-aaaa1111.jpg?w=1200&r=1x1")
        #expect(photo.credit == "Photo : Jane Doe · CC0 · Wikimedia Commons")
    }

    @Test func aPhotoHostedOutsideTheSiteIsRefused() async throws {
        let outside = imageLD.replacingOccurrences(of: "https://esprit-festivalier.fr", with: "https://evil.example.com")
        #expect(try await source(serving: html(jsonLD: outside, credit: creditHTML)).photo(for: "test") == nil)
    }

    @Test func aCreditLinkOutsideCommonsIsRefused() async throws {
        let elsewhere = creditHTML.replacingOccurrences(of: "https://commons.wikimedia.org", with: "https://evil.example.com")
        #expect(try await source(serving: html(jsonLD: imageLD, credit: elsewhere)).photo(for: "test") == nil)
    }

    @Test func theArtistPageOfTheSiteIsAsked() async throws {
        let log = URLLog()
        _ = try await source(serving: page("artist-page-iron-maiden.html"), log: log).photo(for: "iron-maiden")
        #expect(await log.urls == [URL(string: "https://esprit-festivalier.fr/artiste/iron-maiden/")!])
    }

    @Test func anArtistTheSiteDoesNotKnowGivesNil() async throws {
        #expect(try await source(serving: Data(), status: 404).photo(for: "nobody") == nil)
    }

    @Test func aServerErrorIsThrownNotHiddenAsNoPhoto() async throws {
        await #expect(throws: ArticleContentError.httpStatus(500)) {
            try await source(serving: Data(), status: 500).photo(for: "iron-maiden")
        }
    }

    @Test func aNetworkFailureIsThrown() async throws {
        struct Offline: Error {}
        let offline = SitePageArtistPhotoSource(load: { _ in throw Offline() })
        await #expect(throws: Offline.self) { try await offline.photo(for: "iron-maiden") }
    }

    @Test(arguments: ["", "../author/x", "iron maiden", "Iron-Maiden", "a/b", "x?y=1"])
    func anIdThatIsNotASlugIsNeverRequested(_ id: String) async throws {
        let log = URLLog()
        let photo = try? await source(serving: page("artist-page-iron-maiden.html"), log: log).photo(for: id)
        #expect(photo == nil)
        #expect(await log.urls.isEmpty, "nothing may be requested for « \(id) »")
    }
}
