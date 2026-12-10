import Foundation
import Testing
import EFDomain

// STORY-101 « Écouter sur… »: Apple Music, Spotify and Deezer links on the artist page, no API, no key:
// a search URL on the artist name (universal link: opens the app if installed, else the site).
// Assumed API (EFDomain):
//   public enum MusicService: CaseIterable, Sendable { case appleMusic, spotify, deezer
//       public var title: String                          // « Apple Music », « Spotify », « Deezer »
//       public func searchURL(for artist: String) -> URL }
// The name is percent-encoded: « & » and « + » must not cut or change the query; spaces are %20.

@Suite struct MusicServiceTests {
    @Test func theThreeServicesAreListedInThisOrder() {
        #expect(MusicService.allCases.map(\.title) == ["Apple Music", "Spotify", "Deezer"])
    }

    @Test(arguments: [
        (MusicService.appleMusic, "https://music.apple.com/fr/search?term=Orelsan"),
        (MusicService.spotify, "https://open.spotify.com/search/Orelsan"),
        (MusicService.deezer, "https://www.deezer.com/fr/search/Orelsan")
    ])
    func aPlainNameGoesInTheSearchURL(_ service: MusicService, _ expected: String) {
        #expect(service.searchURL(for: "Orelsan").absoluteString == expected)
    }

    @Test(arguments: [
        (MusicService.appleMusic, "https://music.apple.com/fr/search?term=Iron%20Maiden"),
        (MusicService.spotify, "https://open.spotify.com/search/Iron%20Maiden"),
        (MusicService.deezer, "https://www.deezer.com/fr/search/Iron%20Maiden")
    ])
    func spacesArePercentEncoded(_ service: MusicService, _ expected: String) {
        #expect(service.searchURL(for: "Iron Maiden").absoluteString == expected)
    }

    @Test(arguments: [
        (MusicService.appleMusic, "https://music.apple.com/fr/search?term=M%C3%B6tley%20Cr%C3%BCe"),
        (MusicService.spotify, "https://open.spotify.com/search/M%C3%B6tley%20Cr%C3%BCe"),
        (MusicService.deezer, "https://www.deezer.com/fr/search/M%C3%B6tley%20Cr%C3%BCe")
    ])
    func accentsArePercentEncoded(_ service: MusicService, _ expected: String) {
        #expect(service.searchURL(for: "Mötley Crüe").absoluteString == expected)
    }

    @Test(arguments: [
        (MusicService.appleMusic, "https://music.apple.com/fr/search?term=Simon%20%26%20Garfunkel"),
        (MusicService.spotify, "https://open.spotify.com/search/Simon%20%26%20Garfunkel"),
        (MusicService.deezer, "https://www.deezer.com/fr/search/Simon%20%26%20Garfunkel")
    ])
    func anAmpersandDoesNotBreakTheQuery(_ service: MusicService, _ expected: String) {
        #expect(service.searchURL(for: "Simon & Garfunkel").absoluteString == expected)
    }

    @Test(arguments: [
        (MusicService.appleMusic, "https://music.apple.com/fr/search?term=Florence%20%2B%20the%20Machine"),
        (MusicService.spotify, "https://open.spotify.com/search/Florence%20%2B%20the%20Machine"),
        (MusicService.deezer, "https://www.deezer.com/fr/search/Florence%20%2B%20the%20Machine")
    ])
    func aPlusSignIsNotReadAsASpace(_ service: MusicService, _ expected: String) {
        #expect(service.searchURL(for: "Florence + the Machine").absoluteString == expected)
    }

    @Test func theAppleMusicQueryReadsBackAsTheExactName() throws {
        for name in ["Simon & Garfunkel", "Florence + the Machine", "Mötley Crüe", "AC/DC", "Sum 41"] {
            let url = MusicService.appleMusic.searchURL(for: name)
            let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
            #expect(items.count == 1, "\(name): one query item only")
            #expect(items.first?.name == "term")
            #expect(items.first?.value == name, "\(name): the term is the exact name")
        }
    }

    @Test(arguments: MusicService.allCases)
    func aSlashInTheNameStaysInsideTheSearchTerm(_ service: MusicService) {
        let url = service.searchURL(for: "AC/DC")
        #expect(url.absoluteString.contains("AC%2FDC"), "\(url)")
    }
}
