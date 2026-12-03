import Testing
import EFDomain

// STORY-056, FR-028, ADR-007 "Liens internes": « artiste → E8 si l'artiste est connu (nom normalisé) ».
// `/artiste/<slug>/` is the slug WordPress makes of the name; the app's ids are slugs made by another
// hand ("À L'Aube" is `a-l-aube`, the site may say `a-laube`). The two sides are compared on the name
// with case, accents and punctuation removed.
// Assumed API (EFDomain): `Artist.matches(siteSlug: String) -> Bool`.

private func artist(_ name: String) -> Artist { Artist(id: "any-id", name: name) }

@Suite struct ArtistSiteSlugTests {
    @Test(arguments: [
        ("Orelsan", "orelsan"),
        ("Feu! Chatterton", "feu-chatterton"),
        ("Ben Harper & The Innocent Criminals", "ben-harper-the-innocent-criminals"),
        ("À L'Aube", "a-laube"),
        ("À L'Aube", "a-l-aube"),
        ("Gaëtan Roussel", "gaetan-roussel"),
        ("Raphaël", "raphael"),
        ("Nick Cave & The Bad Seeds", "nick-cave-the-bad-seeds")
    ])
    func aSlugOfTheNameMatchesTheArtist(_ name: String, _ slug: String) {
        #expect(artist(name).matches(siteSlug: slug))
    }

    @Test(arguments: ["vald", "orelsan-2", "orel", "", "m"])
    func aSlugOfAnotherNameDoesNotMatch(_ slug: String) {
        #expect(!artist("Orelsan").matches(siteSlug: slug))
    }

    @Test func theSlugIsReadWithoutCase() {
        #expect(artist("Feu! Chatterton").matches(siteSlug: "Feu-Chatterton"))
    }
}
