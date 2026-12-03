import Foundation
import Testing
import EFDomain
import EFData

// STORY-057 (E16): what the author list does when a page fails (assumed API and decisions: AuthorPageModelTests.swift).
// Fakes: AuthorPageTestSupport.swift.

@MainActor private func model(_ source: any AuthorSource) -> AuthorPageModel {
    AuthorPageModel(author: manoRef, source: source)
}

@MainActor @Suite struct AuthorPageModelFailureTests {
    // MARK: - Failures

    @Test func aFirstPageWithoutNetworkIsOffline() async {
        let model = model(PagedAuthorSource([1: [.failure(noNetwork)]]))

        await model.load()

        #expect(model.state == .failed(.offline))
        #expect(model.articles.isEmpty)
        #expect(model.name == "Mano Le Bris", "the header stays")
        #expect(model.bio == "Reporter bénévole pour Esprit Festivalier")
    }

    @Test func aFirstPageThatCannotBeReadIsUnreadable() async {
        for error: any Error in [ArticleContentError.unreadable, ArticleContentError.httpStatus(404), URLError(.badServerResponse)] {
            let model = model(PagedAuthorSource([1: [.failure(error)]]))

            await model.load()

            #expect(model.state == .failed(.unreadable), "\(error)")
        }
    }

    @Test func retryAfterAFailedFirstPageAsksThePageOneAgain() async {
        let source = PagedAuthorSource([1: [.failure(noNetwork), .success(pageOf([1, 2], more: true))]])
        let model = model(source)
        await model.load()

        await model.retry()

        #expect(model.state == .loaded)
        #expect(model.articles == [1, 2].map(articleSummary))
        #expect(await source.pages == [1, 1])
    }

    @Test func aFailedNextPageKeepsWhatIsShown() async {
        let source = PagedAuthorSource([1: [.success(pageOf([1, 2], more: true))], 2: [.failure(noNetwork)]])
        let model = model(source)
        await model.load()

        await model.loadMore()

        #expect(model.state == .loaded)
        #expect(model.articles == [1, 2].map(articleSummary))
        #expect(model.moreFailure == .offline)
        #expect(model.hasMore)
        #expect(!model.isLoadingMore)
    }

    @Test func aNextPageThatCannotBeReadIsUnreadableBelowTheList() async {
        let source = PagedAuthorSource([1: [.success(pageOf([1], more: true))], 2: [.failure(ArticleContentError.httpStatus(500))]])
        let model = model(source)
        await model.load()

        await model.loadMore()

        #expect(model.moreFailure == .unreadable)
        #expect(model.articles == [articleSummary(1)])
    }

    @Test func retryAfterAFailedNextPageAsksThatPageNotTheNextOne() async {
        let source = PagedAuthorSource([
            1: [.success(pageOf([1, 2], more: true))],
            2: [.failure(noNetwork), .success(pageOf([3], more: false))]
        ])
        let model = model(source)
        await model.load()
        await model.loadMore()

        await model.retry()

        #expect(model.articles == [1, 2, 3].map(articleSummary))
        #expect(model.moreFailure == nil)
        #expect(!model.hasMore)
        #expect(await source.pages == [1, 2, 2])
    }

    @Test func retryDoesNotAskPageOneAgainWhenOnlyTheNextPageFailed() async {
        let source = PagedAuthorSource([1: [.success(pageOf([1], more: true))], 2: [.failure(noNetwork)]])
        let model = model(source)
        await model.load()
        await model.loadMore()

        await model.retry()

        #expect(await source.pages == [1, 2, 2])
        #expect(model.articles == [articleSummary(1)])
    }

    @Test func loadMoreAfterAFailedNextPageAlsoTriesThatPageAgain() async {
        // Scrolling to the end again is a retry too.
        let source = PagedAuthorSource([
            1: [.success(pageOf([1], more: true))], 2: [.failure(noNetwork), .success(pageOf([2], more: false))]
        ])
        let model = model(source)
        await model.load()
        await model.loadMore()

        await model.loadMore()

        #expect(model.moreFailure == nil)
        #expect(model.articles == [1, 2].map(articleSummary))
        #expect(await source.pages == [1, 2, 2])
    }

    @Test func aNextPageFailingTwiceStaysFailedWithTheListKept() async {
        let source = PagedAuthorSource([1: [.success(pageOf([1], more: true))], 2: [.failure(noNetwork)]])
        let model = model(source)
        await model.load()
        await model.loadMore()

        await model.retry()

        #expect(model.moreFailure == .offline)
        #expect(model.articles == [articleSummary(1)])
    }
}
