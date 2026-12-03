import Foundation
import Testing
import EFDomain
import EFData

// STORY-057 review, regression against main: a « Lire aussi » block whose heading holds no link takes the
// first link of the block (the template of the site: ArticleReaderModelTests.readAlsoOpensWhereItsLinkBelongs
// uses a span; a heading without link must do the same).

@Suite struct ReadAlsoFallbackTests {
    private func readAlso(_ html: String) async throws -> [ArticleSummary] {
        try await blocks(ofBody: "<p>Texte.</p>" + html).compactMap {
            if case let .readAlso(summary) = $0 { summary } else { nil }
        }
    }

    @Test(arguments: ["h2", "h3", "h4"])
    func aHeadingWithoutALinkFallsBackToTheFirstLinkOfTheBlock(_ heading: String) async throws {
        let found = try await readAlso("""
            <aside class="read-also"><\(heading)>Lire aussi</\(heading)>\
            <a href="/un-autre-article-10001/">Un autre article</a></aside>
            """)

        #expect(found.map(\.title) == ["Un autre article"])
        #expect(found.map(\.key) == [ArticleKey(rawValue: "10001")])
        #expect(found.first?.url == site("/un-autre-article-10001/"))
    }

    @Test func aHeadingThatHoldsTheLinkStillGivesItsLink() async throws {
        let found = try await readAlso("""
            <aside class="read-also"><h3><a href="/titre-10002/">Le titre</a></h3>\
            <a href="/ailleurs-10003/">Ailleurs</a></aside>
            """)

        #expect(found.map(\.key) == [ArticleKey(rawValue: "10002")])
        #expect(found.first?.title == "Le titre")
    }

    @Test func aBlockWithoutAnyLinkGivesNoBlock() async throws {
        let found = try await readAlso("<aside class=\"read-also\"><h3>Lire aussi</h3></aside>")

        #expect(found.isEmpty)
    }
}
