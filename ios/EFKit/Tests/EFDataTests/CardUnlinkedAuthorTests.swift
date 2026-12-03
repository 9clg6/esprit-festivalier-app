import Foundation
import Testing
import EFDomain
import EFData

// STORY-057 review: a card whose author is written without a link keeps the real name, and the
// sponsored mark (span.sponsored-tag, « Collaboration commerciale ») is never taken for it. No author =
// nil. The mark of the card is still read (isSponsored).

private let mark = "<span class=\"sponsored-tag\">Collaboration commerciale</span>"
private let time = "<time datetime=\"2026-11-25T09:00:00.000Z\">25 novembre 2026</time>"

/// A card whose `p.meta` is exactly `meta`.
private func card(_ meta: String, path: String = "/un-article-10001/") -> String {
    """
    <article class="card card-row"><div class="card-body"><a class="cat" href="/category/actu/">Actu</a>\
    <h2><a href="\(path)">Un titre</a></h2><p class="meta">\(meta)</p></div></article>
    """
}

@Suite struct CardUnlinkedAuthorTests {
    private func first(_ meta: String) async throws -> ArticleSummary {
        try #require(try await authorProfile(AuthorPage.page(cards: [card(meta)])).articles.first)
    }

    @Test func theMarkAfterAnUnlinkedAuthorWithoutDateIsNotPartOfTheName() async throws {
        let summary = try await first("Marie Martin · \(mark)")

        #expect(summary.author == "Marie Martin")
        #expect(summary.isSponsored == true)
    }

    @Test func theMarkBeforeAnUnlinkedAuthorIsNotPartOfTheName() async throws {
        let summary = try await first("\(mark) · Marie Martin · \(time)")

        #expect(summary.author == "Marie Martin")
        #expect(summary.isSponsored == true)
    }

    @Test func aCardWithOnlyTheMarkHasNoAuthor() async throws {
        let summary = try await first(mark)

        #expect(summary.author == nil)
        #expect(summary.isSponsored == true)
    }

    @Test func aCardWithTheMarkAndADateButNoAuthorHasNoAuthor() async throws {
        let summary = try await first("\(time) · \(mark)")

        #expect(summary.author == nil)
        #expect(summary.publishedAt != nil)
    }

    @Test func anUnlinkedAuthorBeforeTheDateAndTheMarkKeepsTheName() async throws {
        let summary = try await first("Marie Martin · \(time) · \(mark)")

        #expect(summary.author == "Marie Martin")
        #expect(summary.authorSlug == nil, "no link, no slug")
        #expect(summary.isSponsored == true)
    }

    @Test func aLinkedAuthorWithTheMarkKeepsTheLinkedName() async throws {
        let summary = try await first("<a href=\"/author/marie-martin/\">Marie Martin</a> · \(mark)")

        #expect(summary.author == "Marie Martin")
        #expect(summary.authorSlug == "marie-martin")
    }

    @Test func theSameHoldsForARelatedCard() async throws {
        let html = String(bytes: ArticlePage.page(body: "<p>Texte.</p>"), encoding: .utf8) ?? ""
        let related = "<section class=\"related\">\(card("Marie Martin · \(mark)"))</section>"
        let page = html.replacingOccurrences(of: "</article>", with: related + "</article>")

        let found = try await readArticle(Data(page.utf8)).related

        #expect(found.map(\.author) == ["Marie Martin"])
    }
}
