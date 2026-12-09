import Foundation
import Testing
import EFDomain

// STORY-095 « Photos d'artistes » (decision of 2026-12-09: photos come from Wikimedia Commons, free licences,
// the credit is shown, no photo keeps the initials).
// Source (coordinator, 2026-12-09): the site rehosts the Commons photo and writes the credit itself.
// Assumed API (EFDomain):
//   struct ArtistPhoto: Sendable, Codable, Hashable {
//       init(imageURL: URL, credit: String, creditURL: URL)
//       let imageURL: URL         // the site's square (r=1x1) variant
//       let credit: String        // as the site writes it: « Photo : Anne Varak · CC BY 2.0 · Wikimedia Commons »
//       let creditURL: URL        // the Commons file page
//       func resized(toWidth: Int) -> URL   // same image, `w` set (avatars ask for a small one)
//   }
//   Artist.photo: ArtistPhoto?          // init(id:name:photo: = nil)
//   FestivalSheet.ArtistAvatar.photo: ArtistPhoto?   // the avatar shows it, initials otherwise
//   protocol ArtistPhotoSource: Sendable { func photo(for artistId: Artist.ID) async throws -> ArtistPhoto? }

private let commonsFile = URL(string: "https://commons.wikimedia.org/wiki/File:Iron_Maiden_Irvine_2008.jpg")!

private func photo(credit: String = "Photo : Anne Varak · CC BY 2.0 · Wikimedia Commons") -> ArtistPhoto {
    ArtistPhoto(
        imageURL: URL(string: "https://esprit-festivalier.fr/media/2026/10/artiste-iron-maiden-c76a58a2.jpg?w=1200&r=1x1")!,
        credit: credit, creditURL: commonsFile)
}

@Suite struct ArtistPhotoTests {
    @Test func theCreditIsKeptAsTheSiteWritesIt() {
        #expect(photo().credit == "Photo : Anne Varak · CC BY 2.0 · Wikimedia Commons")
        #expect(photo().creditURL == commonsFile)
    }

    @Test func anAvatarAsksForASmallerWidthOfTheSameSquareImage() throws {
        let small = photo().resized(toWidth: 96)
        let items = try #require(URLComponents(url: small, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(small.path == "/media/2026/10/artiste-iron-maiden-c76a58a2.jpg")
        #expect(items.first { $0.name == "w" }?.value == "96")
        #expect(items.first { $0.name == "r" }?.value == "1x1", "still the square variant")
        #expect(items.filter { $0.name == "w" }.count == 1)
    }
}

@Suite struct ArtistPhotoModelTests {
    @Test func anArtistHasNoPhotoByDefault() {
        #expect(Artist(id: "gojira", name: "Gojira").photo == nil)
    }

    @Test func anArtistKeepsItsPhoto() {
        #expect(Artist(id: "iron-maiden", name: "Iron Maiden", photo: photo()).photo == photo())
    }

    @Test func aStoredArtistWithoutPhotoStillDecodes() throws {
        let json = Data(#"{"id":"anthrax","name":"Anthrax"}"#.utf8)
        let artist = try JSONDecoder().decode(Artist.self, from: json)
        #expect(artist == Artist(id: "anthrax", name: "Anthrax"))
    }

    @Test func aPhotoSurvivesTheRoundTripToDisk() throws {
        let artist = Artist(id: "iron-maiden", name: "Iron Maiden", photo: photo())
        let back = try JSONDecoder().decode(Artist.self, from: JSONEncoder().encode(artist))
        #expect(back == artist)
        #expect(back.photo?.creditURL == commonsFile)
    }
}

@Suite struct FestivalSheetArtistPhotoTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        return calendar
    }()

    private func avatars(_ artists: [Artist]) -> [FestivalSheet.ArtistAvatar] {
        let start = try! Date("2027-06-17T00:00:00+02:00", strategy: .iso8601)
        let festival = Festival(
            id: "hellfest", name: "Hellfest", city: "Clisson", latitude: 47.09, longitude: -1.28,
            startDate: start, endDate: start.addingTimeInterval(4 * 86_400), website: URL(string: "https://www.example.org/")!,
            description: "", ticketURL: nil)
        let sheet = FestivalSheet(
            detail: FestivalDetail(festival: festival, stages: [], performances: []), artists: artists,
            participants: nil, isGoing: false, invitation: nil, calendar: calendar,
            now: try! Date("2026-12-09T12:00:00+01:00", strategy: .iso8601))
        return sheet.artistAvatars
    }

    @Test func anAvatarCarriesTheArtistsPhotoAndAnAvatarWithoutPhotoKeepsItsInitials() {
        let result = avatars([
            Artist(id: "iron-maiden", name: "Iron Maiden", photo: photo()),
            Artist(id: "gojira", name: "Gojira")
        ])
        #expect(result[0].photo == photo())
        #expect(result[0].initials == "IM")
        #expect(result[1].photo == nil)
        #expect(result[1].initials == "G")
    }
}
