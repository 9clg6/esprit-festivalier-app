import Foundation
import Testing
import EFDomain
import EFData

// STORY-062 « Source mock paginée pour les tests et les aperçus »: `MockArticleListSource` serves a section's
// ARCHIVE for `.category(slug:)`: older articles, several pages, then no next page. Other refs keep today's answer
// (the demo articles, ArticleListFlowTests of STORY-059).
// Contract (also read by the UI test CategoryArchivesFlowTests):
// - for `.category(slug: "programmation")`, with `pageSize: 3`, the archive is 5 articles titled
//   « Archive Programmation 1 » … « Archive Programmation 5 » (category .programmation), two pages (3 + 2),
//   `hasMore` true then false. A page past the end is empty with `hasMore` false.
// - their keys are none of the demo articles' keys (the demo feed and the archive never overlap by chance).
// - another section's slug has its own archive in the same shape (« Archive <Section> n »): not tested here.

@Suite struct MockArticleListSourceCategoryTests {
    private let ref = ArticleListRef.category(slug: "programmation")

    @Test func theArchiveIsPagedThenEnds() async throws {
        let source = MockArticleListSource(pageSize: 3)

        let first = try await source.list(ref, page: 1)
        let second = try await source.list(ref, page: 2)
        let third = try await source.list(ref, page: 3)

        #expect(first.articles.map(\.title) == (1...3).map { "Archive Programmation \($0)" })
        #expect(first.hasMore)
        #expect(second.articles.map(\.title) == ["Archive Programmation 4", "Archive Programmation 5"])
        #expect(!second.hasMore)
        #expect(third.articles.isEmpty)
        #expect(!third.hasMore)
        #expect(first.articles.allSatisfy { $0.category == .programmation })
    }

    @Test func noArticleIsOnTwoPagesOrInTheDemoFeed() async throws {
        let source = MockArticleListSource(pageSize: 3)
        let archive = try await source.list(ref, page: 1).articles + source.list(ref, page: 2).articles
        let demo = try await MockArticleSource().articles(category: nil).map { ArticleKey(url: $0.link) }

        #expect(Set(archive.map(\.key)).count == archive.count)
        #expect(Set(archive.map(\.key)).isDisjoint(with: demo))
    }

    @Test func otherListsKeepTheDemoArticles() async throws {
        let source = MockArticleListSource(pageSize: 4)

        let list = try await source.list(.festival(slug: "hellfest"), page: 1)

        #expect(list.articles.count == 4)
        #expect(!list.articles.contains { $0.title.hasPrefix("Archive") })
    }
}
