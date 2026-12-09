import Foundation
import Testing
import EFDomain
import EFData

// STORY-059 (FR-028 « Liens internes », FR-032): a link to a list page of the site opens the generic list
// screen, never Safari. Today `ArticleReaderModel.destination(for:)` already says .festival / .artist /
// .category / .tag (ArticleReaderModelTests: unchanged); the view sent a tag, and a festival, an artist or a
// category the catalogue does not know, to the Safari sheet.
// Assumed API (EFData): `ReaderDestination.articleList: ArticleListRef?` — the list page a destination leads to
// (nil for an article, an author, another site, Mail, Phone, or an ignored link).
// Rule the view applies (FR-028): a festival or an artist the catalogue knows opens its own screen (E5, E8), a
// category the app knows opens the Articles tab filtered; any other one, and every tag, opens the list screen
// for `articleList`. Safari is for other sites only.

@MainActor @Suite struct ArticleListRoutingTests {
    @Test(arguments: [
        (ReaderDestination.festival(slug: "terres-du-son"), ArticleListRef.festival(slug: "terres-du-son")),
        (.artist(slug: "orelsan"), .artist(slug: "orelsan")),
        (.tag(slug: "concert"), .tag(slug: "concert")),
        (.category(slug: "live-report"), .category(slug: "live-report"))
    ])
    func aListPageDestinationHasItsList(_ destination: ReaderDestination, _ list: ArticleListRef) {
        #expect(destination.articleList == list)
    }

    @Test(arguments: [
        ReaderDestination.article(URL(string: "https://esprit-festivalier.fr/a-1/")!), .author(slug: "mano-le-bris"),
        .external(URL(string: "https://example.com/tag/x/")!), .system(URL(string: "mailto:a@b.fr")!), .ignored
    ])
    func anyOtherDestinationHasNoList(_ destination: ReaderDestination) {
        #expect(destination.articleList == nil)
    }

    @Test(arguments: [
        ("https://esprit-festivalier.fr/tag/terres-du-son/", ArticleListRef.tag(slug: "terres-du-son")),
        ("http://www.esprit-festivalier.fr/artiste/orelsan/", .artist(slug: "orelsan")),
        ("https://esprit-festivalier.fr/category/programmation/", .category(slug: "programmation")),
        ("https://esprit-festivalier.fr/festival/terres-du-son/", .festival(slug: "terres-du-son"))
    ])
    func aLinkInAnArticleReachesTheListOfItsPage(address: String, list: ArticleListRef) throws {
        let model = ArticleReaderModel(article: ArticleListRoutingTests.article, source: NoContent())

        let destination = model.destination(for: try #require(URL(string: address)))

        #expect(destination.articleList == list)
    }

    static let article = Article(
        id: "1", title: "Un article", link: URL(string: "https://esprit-festivalier.fr/a-1/")!, category: .actu,
        author: "Chloé Magron", publishedAt: Date(timeIntervalSince1970: 0), imageURL: nil, excerpt: "")

    private struct NoContent: ArticleContentSource {
        func content(at url: URL) async throws -> ArticleContent { throw ArticleContentError.unreadable }
    }
}
