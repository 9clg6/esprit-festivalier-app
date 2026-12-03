import Testing
import EFDomain

// STORY-056, FR-028, ADR-007 "Liens internes": `/category/<slug>/` opens the Articles tab filtered on the
// matching section. The slugs were read on the live site on 2026-12-03.
// Assumed API (EFDomain): `Article.Category.init?(siteSlug: String)`; nil for a slug the app does not know
// (the site may add sections: the link then keeps the Safari sheet until STORY-059).

@Suite struct CategorySiteSlugTests {
    @Test(arguments: [
        ("reports", Article.Category.liveReport),
        ("programmation", .programmation),
        ("interview", .interview),
        ("actu", .actu),
        ("guide", .guide),
        ("decryptage", .decryptage),
        ("chronique", .chronique)
    ])
    func aSiteSlugOpensItsSection(_ slug: String, _ category: Article.Category) {
        #expect(Article.Category(siteSlug: slug) == category)
    }

    @Test(arguments: ["festival", "REPORTS", "", "live-report", "reports/"])
    func anUnknownSlugOpensNothing(_ slug: String) {
        #expect(Article.Category(siteSlug: slug) == nil)
    }

    @Test func everyKnownSectionCanBeReachedFromASiteSlug() {
        let reached = ["reports", "programmation", "interview", "actu", "guide", "decryptage", "chronique"]
            .compactMap { Article.Category(siteSlug: $0) }

        #expect(Set(reached) == Set(Article.Category.known))
    }
}
