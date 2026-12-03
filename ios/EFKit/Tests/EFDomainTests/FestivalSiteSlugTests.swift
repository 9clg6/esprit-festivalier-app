import Foundation
import Testing
import EFDomain

// STORY-056, FR-028, ADR-007 "Liens internes": « festival → E5 si le festival est connu ». `/festival/<slug>/`
// is the slug WordPress gave the page, not always the app's id (`vieilles-charrues` is
// `/festival/les-vieilles-charrues/` on the site). A festival is found from the slug of its `pageURL` or from its id.
// Assumed API (EFDomain): `Festival.matches(siteSlug: String) -> Bool`.

private func festival(id: String, page: String?) -> Festival {
    Festival(
        id: id, name: "Any", city: "Any", latitude: 0, longitude: 0, startDate: .now, endDate: .now,
        website: URL(string: "https://example.com")!, description: "",
        pageURL: page.flatMap(URL.init(string:)))
}

@Suite struct FestivalSiteSlugTests {
    private let charrues = festival(
        id: "vieilles-charrues", page: "https://esprit-festivalier.fr/festival/les-vieilles-charrues/")

    @Test func theSlugOfThePageAddressFindsTheFestival() {
        #expect(charrues.matches(siteSlug: "les-vieilles-charrues"))
    }

    @Test func theIdFindsTheFestival() {
        #expect(charrues.matches(siteSlug: "vieilles-charrues"))
    }

    @Test func aFestivalWithoutPageAddressIsFoundFromItsId() {
        #expect(festival(id: "hellfest", page: nil).matches(siteSlug: "hellfest"))
    }

    @Test func theAddressMayCarryWwwOrNoTrailingSlash() {
        let other = festival(id: "x", page: "https://www.esprit-festivalier.fr/festival/le-x")
        #expect(other.matches(siteSlug: "le-x"))
    }

    @Test(arguments: ["hellfest", "les-eurockeennes-de-belfort", "les-vieilles", "", "festival"])
    func anotherSlugDoesNotFindIt(_ slug: String) {
        #expect(!charrues.matches(siteSlug: slug))
    }

    @Test func aPageAddressOfAnotherKindDoesNotGiveASlug() {
        let odd = festival(id: "odd", page: "https://esprit-festivalier.fr/artiste/orelsan/")
        #expect(!odd.matches(siteSlug: "orelsan"))
    }

    @Test func anEmptySlugNeverMatches() {
        #expect(!festival(id: "", page: nil).matches(siteSlug: ""))
    }
}
