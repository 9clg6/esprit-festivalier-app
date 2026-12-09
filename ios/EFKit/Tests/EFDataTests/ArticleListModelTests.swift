import Foundation
import Testing
import EFDomain
import EFData

// STORY-059 (FR-032, UX E5 « Articles » and the generic list screen): the paged list behind both. Same
// behaviour as `AuthorPageModel` (STORY-057), minus the author head. Style: AuthorPageModelTests.
// Assumed API (EFData):
//   @MainActor @Observable public final class ArticleListModel {
//     public typealias Failure = ArticleReaderModel.Failure                   // offline, unreadable
//     public enum State: Equatable { case loading, loaded, failed(Failure) }  // the first page only
//     public init(ref: ArticleListRef, title: String, source: any ArticleListSource)
//     public var title: String                 // the one given, then the page's
//     public private(set) var articles: [ArticleSummary]   // in order, one per article key
//     public private(set) var state: State
//     public private(set) var hasMore: Bool    // false until loaded
//     public private(set) var moreFailure: Failure?
//     public func load() async                 // page 1 (nothing when already loaded)
//     public func loadMore() async             // the next page; nothing when none, loading, before the first
//     public func retry() async                // page 1 (state .failed) or the next page (moreFailure)
//   }
// An empty loaded list is `.loaded` with no article: the festival sheet hides its section (UX: « les
// sections sans données sont masquées »), the list screen says « Pas encore d'article ».

@MainActor private func model(_ source: any ArticleListSource, ref: ArticleListRef = .category(slug: "programmation")) -> ArticleListModel {
    ArticleListModel(ref: ref, title: "Programmation", source: source)
}

@MainActor @Suite struct ArticleListModelTests {
    @Test func beforeTheFirstPageTheGivenTitleShowsAndNothingElse() {
        let model = model(PagedListSource([:]))

        #expect(model.title == "Programmation")
        #expect(model.articles.isEmpty)
        #expect(model.state == .loading)
        #expect(!model.hasMore)
    }

    @Test func theFirstPageShowsItsArticlesAndTitle() async {
        let source = PagedListSource([1: [.success(listPageOf([1, 2], more: true, title: "Programmations"))]])
        let model = model(source)

        await model.load()

        #expect(model.state == .loaded)
        #expect(model.articles == [1, 2].map(articleSummary))
        #expect(model.title == "Programmations")
        #expect(model.hasMore)
        #expect(await source.pages == [1])
    }

    @Test func itAsksForItsOwnList() async {
        let source = PagedListSource([1: [.success(listPageOf([1], more: false))]])

        await model(source, ref: .festival(slug: "hellfest")).load()

        #expect(await source.refs == [.festival(slug: "hellfest")])
    }

    @Test func anEmptyPageIsLoadedWithNothingToShow() async {
        let model = model(PagedListSource([1: [.success(listPageOf([], more: false))]]))

        await model.load()

        #expect(model.state == .loaded)
        #expect(model.articles.isEmpty)
        #expect(!model.hasMore)
    }

    @Test func loadingTwiceAsksOnlyOnce() async {
        let source = PagedListSource([1: [.success(listPageOf([1], more: false))]])
        let model = model(source)

        await model.load()
        await model.load()

        #expect(await source.pages == [1])
    }

    @Test func theNextPageIsAddedAfterTheFirstWithoutDuplicates() async {
        let source = PagedListSource([
            1: [.success(listPageOf([1, 2], more: true))], 2: [.success(listPageOf([2, 3], more: false))]
        ])
        let model = model(source)
        await model.load()

        await model.loadMore()

        #expect(model.articles == [1, 2, 3].map(articleSummary))
        #expect(!model.hasMore)
        #expect(await source.pages == [1, 2])
    }

    @Test func nothingMoreIsAskedWhenThereIsNoNextPage() async {
        let source = PagedListSource([1: [.success(listPageOf([1], more: false))]])
        let model = model(source)
        await model.load()

        await model.loadMore()

        #expect(await source.pages == [1])
    }

    @Test func loadMoreBeforeTheFirstPageAsksNothing() async {
        let source = PagedListSource([1: [.success(listPageOf([1], more: true))]])

        await model(source).loadMore()

        #expect(await source.pages.isEmpty)
    }

    // MARK: - Failures

    @Test func aFirstPageWithoutNetworkIsOffline() async {
        let model = model(PagedListSource([1: [.failure(URLError(.notConnectedToInternet))]]))

        await model.load()

        #expect(model.state == .failed(.offline))
        #expect(model.articles.isEmpty)
        #expect(model.title == "Programmation", "the title stays")
    }

    @Test func aFirstPageThatCannotBeReadIsUnreadable() async {
        for error: any Error in [ArticleContentError.unreadable, ArticleContentError.httpStatus(404)] {
            let model = model(PagedListSource([1: [.failure(error)]]))

            await model.load()

            #expect(model.state == .failed(.unreadable), "\(error)")
        }
    }

    @Test func retryAfterAFailedFirstPageAsksPageOneAgain() async {
        let source = PagedListSource([1: [.failure(URLError(.notConnectedToInternet)), .success(listPageOf([1, 2], more: false))]])
        let model = model(source)
        await model.load()

        await model.retry()

        #expect(model.state == .loaded)
        #expect(model.articles == [1, 2].map(articleSummary))
        #expect(await source.pages == [1, 1])
    }

    @Test func aFailedNextPageKeepsTheListAndRetryAsksItAgain() async {
        let source = PagedListSource([
            1: [.success(listPageOf([1, 2], more: true))],
            2: [.failure(URLError(.notConnectedToInternet)), .success(listPageOf([3], more: false))]
        ])
        let model = model(source)
        await model.load()

        await model.loadMore()

        #expect(model.state == .loaded)
        #expect(model.articles == [1, 2].map(articleSummary))
        #expect(model.moreFailure == .offline)
        #expect(model.hasMore)

        await model.retry()

        #expect(model.articles == [1, 2, 3].map(articleSummary))
        #expect(model.moreFailure == nil)
        #expect(await source.pages == [1, 2, 2])
    }
}
