import Foundation
import Testing
import EFDomain
import EFData

// The sponsored mark of an article page (ADR-007; seen on the live site 2026-12-03).
// - An article is sponsored when `main#contenu` holds `<p class="sponsored-line">Collaboration commerciale
//   avec …</p>` (right after `div.byline`, in the header).
// - A card (list, related, « Lire aussi ») is sponsored when its `p.meta` holds
//   `<span class="sponsored-tag">Collaboration commerciale</span>` (SiteTemplate.sponsored, unchanged).
// - The cards of an article never make the article sponsored; a `sponsored-tag` alone, in the header, does
//   not either: the live header has none.
// - Cache: copies written by the former reading (parserVersion 1) say a page with sponsored cards is
//   sponsored; reading again is what fixes them, so SiteTemplate.v1.parserVersion rises (>= 2) and the
//   cache, which only serves a copy of its own parser version, reads the page again.
// Assumed API (EFData): SiteTemplate.sponsoredLine: String ("sponsored-line").

private let line = "<p class=\"sponsored-line\">Collaboration commerciale avec Un Festival</p>"
private let sponsoredCard = AuthorPage.card("/lie-10001/", "Lié marqué", heading: "h3", sponsored: true)
private let plainCard = AuthorPage.card("/lie-10002/", "Lié libre", heading: "h3")

/// An article page: the head (byline last, then `extra`), the related section and extra body markup.
private func page(extra: String = "", related: [String] = [], body: String = "<p>Texte.</p>") -> Data {
    let html = String(bytes: ArticlePage.page(head: ArticlePage.defaultHead + extra, body: body), encoding: .utf8) ?? ""
    let section = related.isEmpty ? "" : "<section class=\"related\">\(related.joined())</section>"
    return Data(html.replacingOccurrences(of: "</article>", with: section + "</article>").utf8)
}

@Suite struct SponsoredArticleTests {
    @Test func anArticleWithTheSponsoredLineIsSponsored() async throws {
        #expect(try await readArticle(page(extra: line)).isSponsored)
    }

    @Test func anArticleWithoutItIsNot() async throws {
        #expect(try await !readArticle(page()).isSponsored)
    }

    @Test func theLineIsEnoughWhateverItsText() async throws {
        let other = "<p class=\"sponsored-line\">Partenariat</p>"

        #expect(try await readArticle(page(extra: other)).isSponsored)
    }

    @Test func sponsoredRelatedCardsDoNotMakeTheArticleSponsored() async throws {
        let article = try await readArticle(page(related: [sponsoredCard, plainCard]))

        #expect(!article.isSponsored)
        #expect(article.related.map { $0.isSponsored == true } == [true, false], "the cards keep their own mark")
    }

    @Test func aSponsoredLireAussiCardDoesNotMakeTheArticleSponsored() async throws {
        let block = """
            <aside class="read-also"><h3><a href="/lie-10003/">Lié</a></h3>\
            <p class="meta"><span class="sponsored-tag">Collaboration commerciale</span></p></aside>
            """

        let article = try await readArticle(page(body: "<p>Texte.</p>" + block))
        let marked = article.blocks.compactMap { if case let .readAlso(summary) = $0 { summary } else { nil } }

        #expect(!article.isSponsored)
        #expect(marked.map { $0.isSponsored == true } == [true])
    }

    @Test func aSponsoredArticleWithPlainCardsKeepsItsCardsPlain() async throws {
        let article = try await readArticle(page(extra: line, related: [plainCard]))

        #expect(article.isSponsored)
        #expect(article.related.map { $0.isSponsored == true } == [false])
    }

    @Test func aTagAloneInTheHeaderIsNotTheMarkOfAnArticle() async throws {
        let tag = "<span class=\"sponsored-tag\">Collaboration commerciale</span>"

        #expect(try await !readArticle(page(extra: tag)).isSponsored)
    }

    @Test func theLineMarkerComesFromTheTemplate() async throws {
        var template = SiteTemplate.v1
        template.sponsoredLine = "promo-line"
        let promo = line.replacingOccurrences(of: "sponsored-line", with: "promo-line")

        #expect(try await readArticle(page(extra: promo), template: template).isSponsored)
        #expect(try await !readArticle(page(extra: promo)).isSponsored)
        #expect(try await !readArticle(page(extra: line), template: template).isSponsored)
    }

    // MARK: - Copies cached by the former reading

    @Test func aCopyCachedByTheFormerReadingIsReadAgainAndCorrected() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "Sponsored-\(UUID().uuidString)")
        let url = ArticlePage.synthetic
        let former = try await readArticle(page(related: [sponsoredCard]))
        let stale = ArticleContent(
            key: former.key, url: former.url, title: former.title, chapo: former.chapo, category: former.category,
            author: former.author, festival: former.festival, publishedAt: former.publishedAt, modifiedAt: nil,
            readingMinutes: former.readingMinutes, cover: former.cover, blocks: former.blocks, tags: former.tags,
            related: former.related, isSponsored: true, parserVersion: 1)
        _ = try await CachedArticleContentSource(
            wrapping: FixedArticleSource(stale), directory: directory, parserVersion: 1).content(at: url)

        let fresh = try await CachedArticleContentSource(
            wrapping: SitePageArticleContentSource(load: { served(page(related: [sponsoredCard]), at: $0) }),
            directory: directory
        ).content(at: url)

        #expect(!fresh.isSponsored, "the copy of the former reading was not served")
        #expect(fresh.parserVersion == SiteTemplate.v1.parserVersion)
        #expect(fresh.parserVersion > 1)
    }
}

private struct FixedArticleSource: ArticleContentSource {
    let article: ArticleContent
    init(_ article: ArticleContent) { self.article = article }
    func content(at url: URL) async throws -> ArticleContent { article }
}
