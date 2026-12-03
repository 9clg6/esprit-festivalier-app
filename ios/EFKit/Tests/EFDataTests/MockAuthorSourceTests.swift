import Foundation
import Testing
import EFDomain
import EFData

// STORY-057 (ADR-007 "2. Auteurs": `MockAuthorSource` sur JSON embarqué; sprint plan: a paginated mock for
// tests and previews). Built on the bundled demo articles (Resources/articles.json), where
// "Sébastien Martinez" signs 3 articles and "Marlo Kerleroux" 1.
// Assumed API (EFData): struct MockAuthorSource: AuthorSource { init(pageSize: Int = 10) }
//   (the bundled demo has no author with more than 3 articles: a small page size is how a test or a
//   preview gets several pages).
//   EFDomain: SourceError.authorNotFound(String) next to festivalNotFound.
// Slugs are the site's: the name without accents, lowercase, hyphens ("sebastien-martinez").

@Suite struct MockAuthorSourceTests {
    private let slug = "sebastien-martinez"

    private func demoKeys(of name: String) async throws -> [ArticleKey] {
        try await MockArticleSource().articles(category: nil).filter { $0.author == name }.map { ArticleKey(url: $0.link) }
    }

    @Test func anAuthorOfTheDemoHasHerNameCountAndArticles() async throws {
        let profile = try await MockAuthorSource().author(slug: slug, page: 1)
        let keys = try await demoKeys(of: "Sébastien Martinez")

        try #require(keys.count == 3)
        #expect(profile.slug == slug)
        #expect(profile.name == "Sébastien Martinez")
        #expect(profile.articleCount == 3)
        #expect(Set(profile.articles.map(\.key)) == Set(keys))
        #expect(!profile.hasMore)
    }

    @Test func aSmallPageSizeSplitsTheListWithoutLossOrDuplicate() async throws {
        let source = MockAuthorSource(pageSize: 2)

        let first = try await source.author(slug: slug, page: 1)
        let second = try await source.author(slug: slug, page: 2)

        #expect(first.articles.count == 2)
        #expect(first.hasMore)
        #expect(second.articles.count == 1)
        #expect(!second.hasMore)
        #expect(first.articleCount == 3 && second.articleCount == 3)
        #expect(Set((first.articles + second.articles).map(\.key)).count == 3)
    }

    @Test func aPageAfterTheLastOneIsEmptyWithoutMore() async throws {
        let profile = try await MockAuthorSource(pageSize: 2).author(slug: slug, page: 3)

        #expect(profile.articles.isEmpty)
        #expect(!profile.hasMore)
    }

    @Test func anUnknownAuthorIsNotFound() async throws {
        await #expect(throws: SourceError.authorNotFound("personne")) {
            try await MockAuthorSource().author(slug: "personne", page: 1)
        }
    }

    @Test func aDemoCardCarriesTheFieldsOfItsDemoArticle() async throws {
        let demo = try await MockArticleSource().articles(category: nil)
        let profile = try await MockAuthorSource().author(slug: slug, page: 1)

        for card in profile.articles {
            let article = try #require(demo.first { ArticleKey(url: $0.link) == card.key })
            #expect(card.title == article.title)
            #expect(card.category == article.category)
            #expect(card.author == "Sébastien Martinez")
            #expect(card.authorSlug == "sebastien-martinez", "the slug of the author, not a guess from the card")
            #expect(card.publishedAt == article.publishedAt)
            #expect(card.imageURL == article.imageURL)
        }
    }

    @Test func aDemoAuthorWithAnAccentInHerNameIsFoundByTheSiteSlug() async throws {
        let profile = try await MockAuthorSource().author(slug: "chloe-magron", page: 1)

        #expect(profile.name == "Chloé Magron")
    }

    @Test func anAuthorOfASingleDemoArticleHasOnePageAndInitials() async throws {
        let profile = try await MockAuthorSource().author(slug: "marlo-kerleroux", page: 1)

        #expect(profile.articles.count == 1)
        #expect(profile.avatarURL == nil, "initials")
        #expect(!profile.hasMore)
    }
}
