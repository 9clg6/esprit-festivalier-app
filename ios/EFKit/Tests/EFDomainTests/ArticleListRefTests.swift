import Foundation
import Testing
import EFDomain

// STORY-059 (FR-032, ADR-007): the four list pages of the site, one value each.
// Fixtures and page structure: EFDataTests/ArticleListTestSupport.swift.
// Assumed API (EFDomain):
//   public enum ArticleListRef: Hashable, Sendable {
//     case festival(slug: String), artist(slug: String), tag(slug: String), category(slug: String)
//     public init?(link: SiteLink)                  // the list pages only; any other link is nil
//     public func address(page: Int) -> URL?        // the page on the site; pages from 1
//   }
//   Festival.siteSlug: String?                      // the slug of `pageURL`; nil without a festival page
// Decisions pinned: tag and category lists have pages (`/page/<n>/` from 2, as the author list); a festival
// or an artist page is one page (the site has no pagination there), so a page beyond 1 has no address; a slug
// the site never writes (anything but a-z, 0-9 and "-") has none either.

@Suite struct ArticleListRefTests {
    private func ref(_ text: String) -> ArticleListRef? { ArticleListRef(link: SiteLink(url: URL(string: text)!)) }

    @Test func eachListPageOfTheSiteIsARef() {
        #expect(ref("https://esprit-festivalier.fr/festival/terres-du-son/") == .festival(slug: "terres-du-son"))
        #expect(ref("https://esprit-festivalier.fr/artiste/orelsan/") == .artist(slug: "orelsan"))
        #expect(ref("https://esprit-festivalier.fr/tag/terres-du-son/") == .tag(slug: "terres-du-son"))
        #expect(ref("https://esprit-festivalier.fr/category/programmation/") == .category(slug: "programmation"))
    }

    @Test func anyOtherLinkIsNotAListPage() {
        #expect(ref("https://esprit-festivalier.fr/author/marlo-kerleroux/") == nil)
        #expect(ref("https://esprit-festivalier.fr/les-festivals-peuvent-ils-encore-etre-politiques-10556/") == nil)
        #expect(ref("https://example.com/tag/terres-du-son/") == nil)
    }

    @Test func theFirstPageIsTheCanonicalAddress() {
        #expect(ArticleListRef.festival(slug: "terres-du-son").address(page: 1)?.absoluteString
            == "https://esprit-festivalier.fr/festival/terres-du-son/")
        #expect(ArticleListRef.artist(slug: "orelsan").address(page: 1)?.absoluteString
            == "https://esprit-festivalier.fr/artiste/orelsan/")
        #expect(ArticleListRef.tag(slug: "terres-du-son").address(page: 1)?.absoluteString
            == "https://esprit-festivalier.fr/tag/terres-du-son/")
        #expect(ArticleListRef.category(slug: "programmation").address(page: 1)?.absoluteString
            == "https://esprit-festivalier.fr/category/programmation/")
    }

    @Test func aTagOrCategoryHasPagesFromTwo() {
        #expect(ArticleListRef.category(slug: "programmation").address(page: 2)?.absoluteString
            == "https://esprit-festivalier.fr/category/programmation/page/2/")
        #expect(ArticleListRef.tag(slug: "terres-du-son").address(page: 3)?.absoluteString
            == "https://esprit-festivalier.fr/tag/terres-du-son/page/3/")
    }

    @Test func aFestivalOrAnArtistIsOnePage() {
        #expect(ArticleListRef.festival(slug: "terres-du-son").address(page: 2) == nil)
        #expect(ArticleListRef.artist(slug: "orelsan").address(page: 2) == nil)
    }

    @Test func noPageBelowOneNorStrangeSlugHasAnAddress() {
        #expect(ArticleListRef.category(slug: "programmation").address(page: 0) == nil)
        #expect(ArticleListRef.tag(slug: "").address(page: 1) == nil)
        #expect(ArticleListRef.tag(slug: "a/../b").address(page: 1) == nil)
        #expect(ArticleListRef.festival(slug: "Terres Du Son").address(page: 1) == nil)
    }

    // MARK: - A festival of the catalogue

    private func festival(pageURL: String?) -> Festival {
        Festival(
            id: "vieilles-charrues", name: "Les Vieilles Charrues", city: "Carhaix", latitude: 0, longitude: 0,
            startDate: .now, endDate: .now, website: URL(string: "https://example.org/")!, description: "",
            pageURL: pageURL.flatMap(URL.init(string:)))
    }

    @Test func aFestivalIsFoundOnTheSiteBySlugOfItsPage() {
        let festival = festival(pageURL: "https://esprit-festivalier.fr/festival/les-vieilles-charrues/")

        #expect(festival.siteSlug == "les-vieilles-charrues", "not its id")
    }

    @Test func aFestivalWithoutAPageOnTheSiteHasNoSlug() {
        #expect(festival(pageURL: nil).siteSlug == nil)
        #expect(festival(pageURL: "https://esprit-festivalier.fr/a-propos/").siteSlug == nil)
        #expect(festival(pageURL: "https://example.org/festival/x/").siteSlug == nil)
    }
}
