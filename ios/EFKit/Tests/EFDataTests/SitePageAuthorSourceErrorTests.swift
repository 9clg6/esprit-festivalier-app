import Foundation
import Testing
import EFDomain
import EFData

// STORY-057: the errors of SitePageAuthorSource are those of SitePageArticleContentSource
// (assumed API and decisions: SitePageAuthorSourceTests.swift).

@Suite struct SitePageAuthorSourceErrorTests {
    @Test func aPageBeyondTheLastOneIsAnHTTP404() async throws {
        let source = SitePageAuthorSource(load: { url in
            url.absoluteString.hasSuffix("/page/99/") ? served(Data(), at: url, status: 404) : served(AuthorPage.page(), at: url)
        })

        await #expect(throws: ArticleContentError.httpStatus(404)) { try await source.author(slug: "chloe-magron", page: 99) }
        #expect(try await source.author(slug: "chloe-magron", page: 98).name == "Chloé Magron", "the fake only refuses 99")
    }

    @Test func aStatusOutsideTwoHundredIsATypedError() async throws {
        for status in [404, 500, 301] {
            await #expect(throws: ArticleContentError.httpStatus(status)) {
                try await authorSource(serving: AuthorPage.page(), status: status).author(slug: "chloe-magron", page: 1)
            }
        }
    }

    @Test func aPageServedFromAnotherHostIsRefused() async throws {
        let elsewhere = URL(string: "https://example.com/author/chloe-magron/")!
        let source = SitePageAuthorSource(load: { _ in served(AuthorPage.page(), at: elsewhere) })

        await #expect(throws: ArticleContentError.redirectedOffSite(elsewhere)) {
            try await source.author(slug: "chloe-magron", page: 1)
        }
    }

    @Test func aLoadingErrorReachesTheCallerUnchanged() async throws {
        let source = SitePageAuthorSource(load: { _ in throw URLError(.notConnectedToInternet) })

        await #expect(throws: URLError(.notConnectedToInternet)) { try await source.author(slug: "chloe-magron", page: 1) }
    }

    @Test func aResponseThatIsNotHTTPIsABadServerResponse() async throws {
        let source = SitePageAuthorSource(load: { url in
            (AuthorPage.page(), URLResponse(url: url, mimeType: nil, expectedContentLength: 0, textEncodingName: nil))
        })

        await #expect(throws: URLError(.badServerResponse)) { try await source.author(slug: "chloe-magron", page: 1) }
    }

    @Test(arguments: ["../admin", "a/b", "chloe magron", "", "chloe?x=1", "chloe#top", "%2e%2e"])
    func aSlugThatCouldLeaveTheAuthorPathIsNeverRequested(_ slug: String) async throws {
        let log = AddressLog()
        let source = authorSource(serving: AuthorPage.page(), log: log)

        await #expect(throws: (any Error).self) { try await source.author(slug: slug, page: 1) }
        #expect(await log.urls.isEmpty)
    }

    @Test(arguments: [0, -1, Int.min])
    func aPageBelowOneIsRefusedWithoutARequest(_ page: Int) async throws {
        let log = AddressLog()
        let source = authorSource(serving: AuthorPage.page(), log: log)

        await #expect(throws: (any Error).self) { try await source.author(slug: "chloe-magron", page: page) }
        #expect(await log.urls.isEmpty)
    }
}
