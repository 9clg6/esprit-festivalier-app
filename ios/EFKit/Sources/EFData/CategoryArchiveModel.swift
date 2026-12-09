import EFDomain
import Foundation
import Observation

/// The Articles tab filtered on a section (FR-031): the feed's articles of that section first, then the older
/// ones of the section's pages `/category/<slug>/`, one page at a time. A failed page keeps the list.
@MainActor @Observable
public final class CategoryArchiveModel {
    public typealias Failure = ArticleReaderModel.Failure

    public private(set) var articles: [ArticleSummary]
    /// True from the start for a section with a slug: nothing is known of its pages yet.
    public private(set) var hasMore: Bool
    public private(set) var moreFailure: Failure?
    private let ref: ArticleListRef?
    private let source: any ArticleListSource
    private var nextPage = 1
    private var isFetching = false
    private var shown: Set<ArticleKey>
    private let feedArticles: [ArticleKey: Article]

    public init(category: Article.Category, feed: [Article], source: any ArticleListSource) {
        let cards = feed.map {
            ArticleSummary(
                key: ArticleKey(url: $0.link), url: $0.link, title: $0.title, category: $0.category,
                author: $0.author, publishedAt: $0.publishedAt, imageURL: $0.imageURL, isSponsored: $0.isSponsored)
        }
        var seen: Set<ArticleKey> = []
        articles = cards.filter { seen.insert($0.key).inserted }
        shown = seen
        feedArticles = Dictionary(feed.map { (ArticleKey(url: $0.link), $0) }) { first, _ in first }
        ref = category.siteSlug.map { .category(slug: $0) }
        hasMore = ref != nil
        self.source = source
    }

    /// The page the next request asks for: changes with each page read, even a page of duplicates.
    public var nextPageNumber: Int { nextPage }

    /// The feed's own article for a card of the feed (its excerpt and text); nil for an archive card.
    public func feedArticle(_ key: ArticleKey) -> Article? { feedArticles[key] }

    /// The next page is being asked for.
    public var isLoadingMore: Bool { isFetching }

    public func loadMore() async {
        guard hasMore, let ref, !isFetching else { return }
        isFetching = true
        defer { isFetching = false }
        do {
            let list = try await source.list(ref, page: nextPage)
            articles += list.articles.filter { shown.insert($0.key).inserted }
            hasMore = list.hasMore
            moreFailure = nil
            nextPage += 1
        } catch {
            if Task.isCancelled || error is CancellationError { return }
            moreFailure = ArticleReaderModel.failure(for: error)
        }
    }

    /// Asks again the page that failed.
    public func retry() async {
        if moreFailure != nil { await loadMore() }
    }
}
