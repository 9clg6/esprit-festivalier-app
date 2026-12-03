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

    // MARK: - isSponsored: Bool? (nil = no mark on the card)

    @Test func aSummaryStoredBeforeTheSponsoredFieldStillDecodes() throws {
        let old = Data("""
            {"key":"1","url":"https://esprit-festivalier.fr/x-1/","title":"X","category":"Actu","author":"Mano",\
            "authorSlug":"mano-le-bris","publishedAt":0,"imageURL":"https://esprit-festivalier.fr/a.jpg"}
            """.utf8)

        let summary = try JSONDecoder().decode(ArticleSummary.self, from: old)

        #expect(summary.isSponsored != true)
        #expect(summary.authorSlug == "mano-le-bris")
        #expect(summary.category == .actu)
    }

    @Test func theSponsoredMarkSurvivesEncodingAndDecoding() throws {
        let marked = ArticleSummary(key: ArticleKey(rawValue: "1"), url: url, title: "X", isSponsored: true)

        let decoded = try JSONDecoder().decode(ArticleSummary.self, from: JSONEncoder().encode(marked))

        #expect(decoded == marked)
        #expect(decoded.isSponsored == true)
        #expect(marked != ArticleSummary(key: ArticleKey(rawValue: "1"), url: url, title: "X"))
    }

    @Test func anArticleCopyWhoseCardsPredateTheFieldStillDecodes() throws {
        let marked = ArticleSummary(
            key: ArticleKey(rawValue: "2"), url: url, title: "Lié", category: .actu, isSponsored: true)
        let article = ArticleContent(
            key: ArticleKey(rawValue: "1"), url: url, title: "T", chapo: nil, category: .actu, author: nil,
            festival: nil, publishedAt: Date(timeIntervalSince1970: 0), modifiedAt: nil, readingMinutes: nil,
            cover: nil, blocks: [.readAlso(marked)], tags: [], related: [marked], isSponsored: true, parserVersion: 1)
        var object = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(article)) as? [String: Any])
        object["related"] = (object["related"] as? [[String: Any]])?.map { $0.filter { $0.key != "isSponsored" } }
        let legacy = try JSONSerialization.data(withJSONObject: object)

        let decoded = try JSONDecoder().decode(ArticleContent.self, from: legacy)

        #expect(decoded.related.map(\.title) == ["Lié"])
        #expect(decoded.related.first?.isSponsored != true)
        #expect(decoded.related.first?.category == .actu)
        #expect(decoded.isSponsored, "the article's own mark is untouched")
    }
}
