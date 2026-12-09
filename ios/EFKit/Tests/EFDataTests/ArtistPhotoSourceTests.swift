import Foundation
import Testing
import EFDomain
import EFData

// STORY-095, the demo side: some demo artists have a photo, some do not. The artist screens read the photo
// from the artist itself, so `MockArtistSource` and `MockArtistPhotoSource` must say the same thing.
// Assumed API (EFData): `MockArtistPhotoSource: ArtistPhotoSource` (init()); `MockArtistSource` fills `Artist.photo`.
// Demo data (decision, the real credits of the real site): iron-maiden « Photo : Anne Varak · CC BY 2.0 · Wikimedia
// Commons » and bring-me-the-horizon « Photo : Birgit Fostervold · CC BY-SA 4.0 · Wikimedia Commons » have a photo;
// limp-bizkit has none. The photo URLs are the site's (https://esprit-festivalier.fr/media/…?w=…&r=1x1).

@Suite struct MockArtistPhotoSourceTests {
    private let source: any ArtistPhotoSource = MockArtistPhotoSource()

    @Test func aDemoArtistHasAPhotoWithItsCredit() async throws {
        let photo = try #require(try await source.photo(for: "iron-maiden"))
        #expect(photo.credit == "Photo : Anne Varak · CC BY 2.0 · Wikimedia Commons")
        #expect(photo.imageURL.scheme == "https")
        #expect(photo.imageURL.host == "esprit-festivalier.fr")
        #expect(photo.creditURL.host == "commons.wikimedia.org")
    }

    @Test func anotherDemoArtistHasAPhotoToo() async throws {
        let photo = try #require(try await source.photo(for: "bring-me-the-horizon"))
        #expect(photo.credit == "Photo : Birgit Fostervold · CC BY-SA 4.0 · Wikimedia Commons")
    }

    @Test func aDemoArtistWithoutPhotoGivesNil() async throws {
        #expect(try await source.photo(for: "limp-bizkit") == nil)
    }

    @Test func anUnknownArtistGivesNilAndDoesNotFail() async throws {
        #expect(try await source.photo(for: "nobody") == nil)
    }

    @Test func theArtistsCarryThePhotoOfThePhotoSource() async throws {
        let artists = try await MockArtistSource().artists(ids: ["iron-maiden", "limp-bizkit"])
        let byId = Dictionary(uniqueKeysWithValues: artists.map { ($0.id, $0) })
        #expect(byId["iron-maiden"]?.photo == (try await source.photo(for: "iron-maiden")))
        #expect(byId["limp-bizkit"]?.photo == nil)
    }

    @Test func notEveryDemoArtistHasAPhoto() async throws {
        let ids = try await MockLineupSource().lineups().flatMap(\.artistIds)
        let artists = try await MockArtistSource().artists(ids: Array(Set(ids)))
        let withPhoto = artists.filter { $0.photo != nil }.count
        #expect(withPhoto >= 2)
        #expect(withPhoto < artists.count, "initials must stay in the demo")
    }
}
