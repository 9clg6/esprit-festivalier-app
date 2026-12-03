import Foundation
import Testing
import EFDomain
import EFData

// What E16 needs from any author source, mock or site (NFR-008: the screens only see `any AuthorSource`).
// The site source reads the trimmed copies of the real pages (Fixtures/author-*.html).

enum AuthorSourceUnderTest: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case mock
    case site

    var testDescription: String { rawValue }

    /// The author the contract is run on: present, with at least one article.
    var slug: String { "marlo-kerleroux" }

    func make() throws -> any AuthorSource {
        switch self {
        case .mock: return MockAuthorSource()
        case .site:
            let page = try AuthorPage.marloPage1()
            return SitePageAuthorSource(load: { url in served(page, at: url) })
        }
    }
}

@Suite struct AuthorSourceContractTests {
    @Test(arguments: AuthorSourceUnderTest.allCases)
    func theProfileIsTheOneAskedFor(_ subject: AuthorSourceUnderTest) async throws {
        let profile = try await subject.make().author(slug: subject.slug, page: 1)

        #expect(profile.slug == subject.slug)
        #expect(profile.name == "Marlo Kerleroux")
        #expect(!profile.articles.isEmpty)
    }

    @Test(arguments: AuthorSourceUnderTest.allCases)
    func everyArticleKeyMatchesItsAddress(_ subject: AuthorSourceUnderTest) async throws {
        let profile = try await subject.make().author(slug: subject.slug, page: 1)

        for article in profile.articles {
            #expect(article.key == ArticleKey(url: article.url), "\(article.title)")
            #expect(SiteLink(url: article.url) == .article(article.key), "\(article.title)")
        }
    }

    @Test(arguments: AuthorSourceUnderTest.allCases)
    func aPageHasNoArticleTwice(_ subject: AuthorSourceUnderTest) async throws {
        let keys = try await subject.make().author(slug: subject.slug, page: 1).articles.map(\.key)

        #expect(Set(keys).count == keys.count)
    }

    @Test(arguments: AuthorSourceUnderTest.allCases)
    func theCountIsNeverBelowTheArticlesOfThePage(_ subject: AuthorSourceUnderTest) async throws {
        let profile = try await subject.make().author(slug: subject.slug, page: 1)

        if let count = profile.articleCount { #expect(count >= profile.articles.count) }
    }
}
