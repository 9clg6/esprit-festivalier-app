import Testing
import Foundation
import EFDomain
import EFData

// Shared by the list-page specs (STORY-059, FR-032, ADR-007). Structure of the four list pages of
// https://esprit-festivalier.fr, checked on 2026-12-09 (fixtures Tests/EFDataTests/Fixtures/list-*.html,
// trimmed, srcset removed):
// - All four are `main#contenu` with ONE `h1.page-title` and `article.card` cards, each card the same markup as
//   the author page's: `a.cat`, `h2 > a`, `p.meta` (author link, `time[datetime]`), `img.thumb`.
// - Differences: /tag/ and /category/ use `article.card.card-row` in `div.listing` (excerpt, side items « À la
//   une » outside the cards; /category/ has `nav.pagination` with `a[rel=next]` to /page/<n>/; /tag/ has none).
//   /festival/ and /artiste/ use `article.card.card-small` inside `section.fest-articles` / `section.artist-articles`
//   (« Nos articles <n> »), no excerpt, no pagination, no author head; the page also holds a timetable,
//   FAQ, bio, listen embeds and « Souvent à l'affiche avec » pills (links, not cards).
// - The title is the h1: festival « Terres du Son », artist « Orelsan », tag « Terres du Son », category
//   « Programmations » (not the category's app name). `p.page-sub`: a count on /tag/, a blurb on /category/.
// So the card reader is shared (`article.card` already matches both); the page reader differs from the author's
// (no `div.author-head`): title = first h1 of `main#contenu`.

struct ListFixture: Sendable, CustomTestStringConvertible {
    let ref: ArticleListRef
    let file: String
    let title: String
    /// Keys of the cards, in the page's order.
    let keys: [String]
    let hasMore: Bool
    var testDescription: String { file }

    func data() throws -> Data { try ArticlePage.fixture(file) }

    static let festival = ListFixture(
        ref: .festival(slug: "terres-du-son"), file: "list-festival-terres-du-son.html", title: "Terres du Son",
        keys: ["10672", "10439", "5547", "5323"], hasMore: false)
    static let artist = ListFixture(
        ref: .artist(slug: "orelsan"), file: "list-artist-orelsan.html", title: "Orelsan",
        keys: ["10689", "10675", "10672"], hasMore: false)
    static let tag = ListFixture(
        ref: .tag(slug: "terres-du-son"), file: "list-tag-terres-du-son.html", title: "Terres du Son",
        keys: ["10672", "10439", "9293"], hasMore: false)
    static let category = ListFixture(
        ref: .category(slug: "programmation"), file: "list-category-programmation.html", title: "Programmations",
        keys: ["10720", "10718", "10716"], hasMore: true)

    static let all = [festival, artist, tag, category]
}

/// A list page on the site's template: a title, cards, pagination.
func listPage(
    title: String? = "Terres du Son", cards: [String] = [], pagination: String = "", main: Bool = true
) -> Data {
    let heading = title.map { "<h1 class=\"page-title\">\($0)</h1>" } ?? ""
    let content = """
        <div class="wrap section listing"><div>\(heading)\(cards.joined())\
        <nav class="pagination" aria-label="Pages">\(pagination)</nav></div>\
        <aside class="side"><h2>À la une</h2><div class="side-item"><a href="/hors-liste-99002/">Hors liste</a></div></aside></div>
        """
    return Data("""
        <!doctype html><html lang="fr"><head><title>Esprit Festivalier</title></head><body>
        \(main ? "<main id=\"contenu\">\(content)</main>" : "<div>\(content)</div>")</body></html>
        """.utf8)
}

/// A card as the site writes it (same markup as `AuthorPage.card`).
func listCard(_ path: String, _ title: String) -> String { AuthorPage.card(path, title) }

func listSource(
    serving data: Data, status: Int = 200, log: AddressLog = AddressLog()
) -> SitePageArticleListSource {
    SitePageArticleListSource(load: { url in
        await log.record(url)
        return served(data, at: url, status: status)
    })
}

// MARK: - Model fakes

func listPageOf(_ numbers: [Int], more: Bool, title: String = "Terres du Son") -> ArticleList {
    ArticleList(title: title, articles: numbers.map(articleSummary), hasMore: more)
}

/// Answers by page number, in order per page (the last answer of a page repeats); records the requests.
actor PagedListSource: ArticleListSource {
    var answers: [Int: [Result<ArticleList, any Error>]]
    private(set) var requested: [(ref: ArticleListRef, page: Int)] = []

    init(_ answers: [Int: [Result<ArticleList, any Error>]]) { self.answers = answers }

    func list(_ ref: ArticleListRef, page: Int) async throws -> ArticleList {
        requested.append((ref, page))
        var queue = answers[page] ?? [.failure(URLError(.fileDoesNotExist))]
        let answer = queue.count > 1 ? queue.removeFirst() : queue[0]
        answers[page] = queue
        return try answer.get()
    }

    var pages: [Int] { requested.map(\.page) }
    var refs: [ArticleListRef] { requested.map(\.ref) }
}
