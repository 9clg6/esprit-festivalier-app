import Foundation
import Testing
import EFDomain

// STORY-057 (E16 shows ArticleCard: image, category, author, date). ArticleSummary gains four optional
// fields, nil by default, so existing call sites and copies already cached on the device keep working.
// Assumed API: ArticleSummary(key:url:title:category: Article.Category? = nil, author: String? = nil,
//   publishedAt: Date? = nil, imageURL: URL? = nil, authorSlug: String? = nil); no excerpt. `authorSlug` comes
//   from the card's /author/<slug>/ link (the name does not give it) and is the LAST init parameter.

@Suite struct ArticleSummaryTests {
    private let url = URL(string: "https://esprit-festivalier.fr/x-10675/")!

    @Test func theInitStillWorksWithTheThreeOriginalArguments() {
        let summary = ArticleSummary(key: ArticleKey(rawValue: "10675"), url: url, title: "X")

        #expect(summary.category == nil)
        #expect(summary.author == nil)
        #expect(summary.publishedAt == nil)
        #expect(summary.imageURL == nil)
    }

    @Test func aCachedSummaryWrittenBeforeTheNewFieldsStillDecodes() throws {
        let old = Data(#"{"key":"10675","url":"https://esprit-festivalier.fr/x-10675/","title":"X"}"#.utf8)

        let summary = try JSONDecoder().decode(ArticleSummary.self, from: old)

        #expect(summary == ArticleSummary(key: ArticleKey(rawValue: "10675"), url: url, title: "X"))
        #expect(summary.category == nil && summary.author == nil)
    }

    @Test func theAuthorSlugIsNilByDefaultAndKeptWhenGiven() throws {
        let plain = ArticleSummary(key: ArticleKey(rawValue: "1"), url: url, title: "X")
        let slugged = ArticleSummary(
            key: ArticleKey(rawValue: "1"), url: url, title: "X", author: "Sébastien Martinez Cerisier",
            authorSlug: "sebastien-martinez")

        #expect(plain.authorSlug == nil)
        #expect(slugged.authorSlug == "sebastien-martinez")
        #expect(plain != slugged)
        let decoded = try JSONDecoder().decode(ArticleSummary.self, from: JSONEncoder().encode(slugged))
        #expect(decoded == slugged)
    }

    @Test func aCopyStoredWithAnAuthorNameButNoSlugStillDecodes() throws {
        let old = Data(#"{"key":"1","url":"https://esprit-festivalier.fr/x-1/","title":"X","author":"Mano Le Bris"}"#.utf8)

        let summary = try JSONDecoder().decode(ArticleSummary.self, from: old)

        #expect(summary.author == "Mano Le Bris")
        #expect(summary.authorSlug == nil)
    }

    @Test func theNewFieldsSurviveEncodingAndDecoding() throws {
        let summary = ArticleSummary(
            key: ArticleKey(rawValue: "10675"), url: url, title: "X", category: .liveReport, author: "Mano Le Bris",
            publishedAt: Date(timeIntervalSince1970: 1_794_000_000),
            imageURL: URL(string: "https://esprit-festivalier.fr/media/a.jpg"))
        let decoder = JSONDecoder()

        let decoded = try decoder.decode(ArticleSummary.self, from: JSONEncoder().encode(summary))

        #expect(decoded == summary)
    }

    @Test func twoSummariesOfTheSameArticleDifferingByAFieldAreDifferent() {
        let plain = ArticleSummary(key: ArticleKey(rawValue: "10675"), url: url, title: "X")
        let tagged = ArticleSummary(key: ArticleKey(rawValue: "10675"), url: url, title: "X", category: .actu)

        #expect(plain != tagged)
    }
}
