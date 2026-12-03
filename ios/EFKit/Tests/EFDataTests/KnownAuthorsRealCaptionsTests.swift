import Foundation
import Testing
import EFDomain
import EFData

// STORY-057 ("tests sur les légendes réelles"): every photo credit of the article fixtures, read by the real
// reader, run against an index of the authors the app has met. Only the credits that name one of them link.

@Suite struct KnownAuthorsRealCaptionsTests {
    private func credits() async throws -> [(caption: String, slug: String)] {
        let articles = [
            try await readArticle(try ArticlePage.orelsanPage(), at: ArticlePage.orelsan),
            try await readArticle(try ArticlePage.terresDuSonPage(), at: ArticlePage.terresDuSon),
            try await readArticle(try ArticlePage.politiquesPage(), at: ArticlePage.politiques),
            try await readArticle(try ArticlePage.syntheticPage())
        ]
        var index = KnownAuthors()
        for name in ["Mano Le Bris", "Marlo Kerleroux", "Chloé Magron", "Sébastien Martinez"] {
            index.learn(slug: name.folding(options: .diacriticInsensitive, locale: nil)
                .lowercased().replacingOccurrences(of: " ", with: "-"), name: name)
        }
        return articles.flatMap { [$0.cover].compactMap { $0 } + images($0.blocks) }
            .compactMap(\.caption)
            .compactMap { caption in index.slug(inCaption: caption).map { (caption: caption, slug: $0) } }
    }

    @Test func onlyTheCreditsNamingAKnownAuthorLink() async throws {
        let linked = try await credits()

        #expect(linked.map(\.caption) == ["Orelsan / Mano Le Bris @manoverso", "La Warzone - Chloé Magron"])
        #expect(linked.map(\.slug) == ["mano-le-bris", "chloe-magron"])
    }

    @Test func theAuthorOfAnArticleTeachesTheIndexTheNameOfItsCredit() async throws {
        let article = try await readArticle(try ArticlePage.orelsanPage(), at: ArticlePage.orelsan)
        var index = KnownAuthors()
        index.learn(try #require(article.author))

        #expect(index.slug(inCaption: try #require(article.cover?.caption)) == "mano-le-bris")
    }
}
