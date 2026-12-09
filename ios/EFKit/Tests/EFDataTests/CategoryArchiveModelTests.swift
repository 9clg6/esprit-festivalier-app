import Foundation
import Testing
import EFDomain
import EFData

// STORY-062 « Archives par rubrique » (FR-031): the Articles tab filtered on a section shows the feed's articles
// of that section first; at the end of them it keeps loading older articles from the section's pages
// `/category/<slug>/page/<n>/` (the card reader of STORY-059, through `ArticleListSource` with
// `ArticleListRef.category`). Style: ArticleListModelTests.
// Assumed API (EFData):
//   @MainActor @Observable public final class CategoryArchiveModel {
//     public typealias Failure = ArticleReaderModel.Failure
//     public init(category: Article.Category, feed: [Article], source: any ArticleListSource)
//        // `feed`: the feed's articles of that section, newest first, as the tab shows them
//     public private(set) var articles: [ArticleSummary]  // the feed's, then the pages', one per article key
//     public private(set) var hasMore: Bool        // true from the start when the section has a site slug
//                                                  // (nothing is known of the pages yet); then the page's
//     public private(set) var moreFailure: Failure?
//     public var isLoadingMore: Bool
//     public var nextPageNumber: Int               // changes with each page read, even a page of duplicates
//     public func loadMore() async                 // the next page; nothing when none, or already loading
//     public func retry() async                    // the page that failed
//   }
// Decisions: the first archive request is PAGE 1 (`/category/<slug>/`): the feed may hold fewer articles
// than that page, so the overlap is removed by article key, not skipped by page number. The section's
// `siteSlug` (EFDomain, see CategoryAddressTests) picks the ref: `.category(slug: "programmation")`.
// No `load()`: the feed is already there; a feed that is empty still archives.

private let day = Date(timeIntervalSince1970: 1_764_000_000)

private func feedArticle(_ number: Int, _ category: Article.Category = .programmation) -> Article {
    Article(
        id: "feed-\(number)", title: "Flux \(number)", link: URL(string: "https://esprit-festivalier.fr/a-\(number)/")!,
        category: category, author: "Mano", publishedAt: day, imageURL: nil)
}

@MainActor private func model(
    feed: [Int], _ source: any ArticleListSource, category: Article.Category = .programmation
) -> CategoryArchiveModel {
    CategoryArchiveModel(category: category, feed: feed.map { feedArticle($0, category) }, source: source)
}

private func keys(_ model: CategoryArchiveModel) async -> [String] {
    await MainActor.run { model.articles.map(\.key.rawValue) }
}

@MainActor @Suite struct CategoryArchiveModelTests {
    @Test func theFeedArticlesShowFirstAndNothingIsAskedYet() async {
        let source = PagedListSource([:])
        let model = model(feed: [10, 9], source)

        #expect(model.articles.map(\.key.rawValue) == ["10", "9"])
        #expect(model.articles.map(\.title) == ["Flux 10", "Flux 9"])
        #expect(model.hasMore, "the pages are not known yet: more to load")
        #expect(await source.pages.isEmpty)
    }

    @Test func atTheEndTheSectionsOlderArticlesFollowTheFeed() async {
        let source = PagedListSource([1: [.success(listPageOf([8, 7], more: true))]])
        let model = model(feed: [10, 9], source)

        await model.loadMore()

        #expect(model.articles.map(\.key.rawValue) == ["10", "9", "8", "7"])
        #expect(model.hasMore)
        #expect(await source.refs == [.category(slug: "programmation")])
    }

    @Test func aSectionIsAskedByItsSiteSlug() async {
        let source = PagedListSource([1: [.success(listPageOf([1], more: false))]])

        await model(feed: [], source, category: .liveReport).loadMore()

        #expect(await source.refs == [.category(slug: "reports")])
    }

    @Test func anArticleOfTheFeedAndOfAPageIsShownOnce() async {
        let source = PagedListSource([
            1: [.success(listPageOf([10, 9, 8], more: true))], 2: [.success(listPageOf([8, 7], more: false))]
        ])
        let model = model(feed: [10, 9], source)

        await model.loadMore()
        await model.loadMore()

        #expect(model.articles.map(\.key.rawValue) == ["10", "9", "8", "7"])
        #expect(model.articles.first { $0.key.rawValue == "10" }?.title == "Flux 10", "the feed's copy stays")
    }

    @Test func pagesAreAskedInOrderAndStopWhenThereIsNoNextPage() async {
        let source = PagedListSource([
            1: [.success(listPageOf([8], more: true))], 2: [.success(listPageOf([7], more: true))],
            3: [.success(listPageOf([6], more: false))]
        ])
        let model = model(feed: [10], source)

        await model.loadMore()
        await model.loadMore()
        await model.loadMore()
        #expect(!model.hasMore)
        await model.loadMore()

        #expect(model.articles.map(\.key.rawValue) == ["10", "8", "7", "6"])
        #expect(await source.pages == [1, 2, 3])
    }

    @Test func aPageOfOnlyKnownArticlesStillLetsTheNextPageBeAsked() async {
        let source = PagedListSource([
            1: [.success(listPageOf([10, 9], more: true))], 2: [.success(listPageOf([8], more: false))]
        ])
        let model = model(feed: [10, 9], source)
        let before = model.nextPageNumber

        await model.loadMore()

        #expect(model.articles.count == 2)
        #expect(model.hasMore)
        #expect(model.nextPageNumber != before, "the screen sees a new page number and asks again")

        await model.loadMore()

        #expect(model.articles.map(\.key.rawValue) == ["10", "9", "8"])
    }

    @Test func aSectionWithoutAnArchiveAsksNothing() async {
        let source = PagedListSource([1: [.success(listPageOf([1], more: false))]])
        let model = model(feed: [10], source, category: Article.Category(rawValue: "Nouveauté"))

        #expect(!model.hasMore)
        await model.loadMore()

        #expect(model.articles.map(\.key.rawValue) == ["10"])
        #expect(await source.pages.isEmpty)
    }

    @Test func aSectionWithNoFeedArticleStillLoadsItsArchive() async {
        let source = PagedListSource([1: [.success(listPageOf([8, 7], more: false))]])
        let model = model(feed: [], source)

        await model.loadMore()

        #expect(model.articles.map(\.key.rawValue) == ["8", "7"])
    }

    @Test func twoCallsAtOnceAskTheSamePageOnce() async {
        let source = PagedListSource([1: [.success(listPageOf([8], more: true))]])
        let model = model(feed: [10], source)

        async let first: Void = model.loadMore()
        async let second: Void = model.loadMore()
        _ = await (first, second)

        #expect(await source.pages == [1])
    }

    // MARK: - Failures

    @Test func aFailedPageKeepsWhatIsShownAndRetryAsksItAgain() async {
        let source = PagedListSource([
            1: [.success(listPageOf([8], more: true))],
            2: [.failure(URLError(.notConnectedToInternet)), .success(listPageOf([7], more: false))]
        ])
        let model = model(feed: [10, 9], source)
        await model.loadMore()

        await model.loadMore()

        #expect(model.articles.map(\.key.rawValue) == ["10", "9", "8"])
        #expect(model.moreFailure == .offline)
        #expect(model.hasMore, "« Réessayer » stays possible")

        await model.retry()

        #expect(model.articles.map(\.key.rawValue) == ["10", "9", "8", "7"])
        #expect(model.moreFailure == nil)
        #expect(!model.hasMore)
        #expect(await source.pages == [1, 2, 2])
    }

    @Test func aFirstArchivePageThatFailsKeepsTheFeedToo() async {
        let source = PagedListSource([
            1: [.failure(ArticleContentError.unreadable), .success(listPageOf([8], more: false))]
        ])
        let model = model(feed: [10, 9], source)

        await model.loadMore()

        #expect(model.articles.map(\.key.rawValue) == ["10", "9"])
        #expect(model.moreFailure == .unreadable)

        await model.retry()

        #expect(model.articles.map(\.key.rawValue) == ["10", "9", "8"])
        #expect(await source.pages == [1, 1])
    }

    @Test func retryWithoutAFailureAsksNothing() async {
        let source = PagedListSource([1: [.success(listPageOf([8], more: true))]])
        let model = model(feed: [10], source)

        await model.retry()

        #expect(await source.pages.isEmpty)
    }
}
