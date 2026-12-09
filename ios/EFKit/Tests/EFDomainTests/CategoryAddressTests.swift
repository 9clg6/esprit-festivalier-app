import Testing
import EFDomain

// STORY-062 (FR-031): a section of the Articles tab is read on the site at `/category/<slug>/`. The slugs are the
// ones of STORY-056 (`CategorySiteSlugTests`), read the other way.
// Assumed API (EFDomain): `Article.Category.siteSlug: String?`; nil for a section the app has no slug for
// (the site adds sections; the list then has no archive to load).

@Suite struct CategoryAddressTests {
    @Test(arguments: [
        (Article.Category.liveReport, "reports"), (.programmation, "programmation"), (.interview, "interview"),
        (.actu, "actu"), (.guide, "guide"), (.decryptage, "decryptage"), (.chronique, "chronique")
    ])
    func aKnownSectionHasItsSiteSlug(_ category: Article.Category, _ slug: String) {
        #expect(category.siteSlug == slug)
    }

    @Test func aSectionTheAppDoesNotKnowHasNoSlug() {
        #expect(Article.Category(rawValue: "Nouveauté").siteSlug == nil)
    }

    @Test func everyKnownSectionRoundTripsThroughItsSlug() {
        for category in Article.Category.known {
            #expect(category.siteSlug.flatMap { Article.Category(siteSlug: $0) } == category, "\(category.rawValue)")
        }
    }
}
