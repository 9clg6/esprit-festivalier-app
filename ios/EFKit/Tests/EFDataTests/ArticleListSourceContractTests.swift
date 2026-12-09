import Foundation
import Testing
import EFDomain
import EFData

// STORY-059: what the list screen needs from any list source, mock or site (NFR-008).
// The mock answers every ref with the bundled demo articles (decision: smallest mock, enough for previews
// and the UI test; `init(pageSize: Int = 10)`). The site source reads the trimmed pages of Fixtures/list-*.html.

enum ArticleListSourceUnderTest: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case mock
    case site

    var testDescription: String { rawValue }

    func make(_ fixture: ListFixture) throws -> any ArticleListSource {
        switch self {
        case .mock: return MockArticleListSource()
        case .site:
            let page = try fixture.data()
            return SitePageArticleListSource(load: { url in served(page, at: url) })
        }
    }
}

@Suite struct ArticleListSourceContractTests {
    @Test(arguments: ArticleListSourceUnderTest.allCases, ListFixture.all)
    func aListHasATitleAndArticles(_ subject: ArticleListSourceUnderTest, _ fixture: ListFixture) async throws {
        let list = try await subject.make(fixture).list(fixture.ref, page: 1)

        #expect(!list.title.isEmpty)
        #expect(!list.articles.isEmpty)
    }

    @Test(arguments: ArticleListSourceUnderTest.allCases, ListFixture.all)
    func everyArticleKeyMatchesItsAddress(_ subject: ArticleListSourceUnderTest, _ fixture: ListFixture) async throws {
        let list = try await subject.make(fixture).list(fixture.ref, page: 1)

        for article in list.articles {
            #expect(article.key == ArticleKey(url: article.url), "\(article.title)")
            #expect(SiteLink(url: article.url) == .article(article.key), "\(article.title)")
        }
    }

    @Test(arguments: ArticleListSourceUnderTest.allCases, ListFixture.all)
    func aPageHasNoArticleTwice(_ subject: ArticleListSourceUnderTest, _ fixture: ListFixture) async throws {
        let keys = try await subject.make(fixture).list(fixture.ref, page: 1).articles.map(\.key)

        #expect(Set(keys).count == keys.count)
    }
}

@Suite struct MockArticleListSourceTests {
    @Test func theMockPagesTheDemoArticlesWithoutLossOrDuplicate() async throws {
        let demo = try await MockArticleSource().articles(category: nil)
        try #require(demo.count > 2)
        let source = MockArticleListSource(pageSize: 2)
        var keys: [ArticleKey] = []
        var page = 1

        while true {
            let list = try await source.list(.category(slug: "programmation"), page: page)
            keys += list.articles.map(\.key)
            if !list.hasMore { break }
            page += 1
            try #require(page < 100, "hasMore never ends")
        }

        #expect(Set(keys) == Set(demo.map { ArticleKey(url: $0.link) }))
        #expect(keys.count == demo.count)
    }

    @Test func aPageAfterTheLastIsEmptyWithoutMore() async throws {
        let list = try await MockArticleListSource(pageSize: 2).list(.tag(slug: "x"), page: 500)

        #expect(list.articles.isEmpty)
        #expect(!list.hasMore)
    }
}
