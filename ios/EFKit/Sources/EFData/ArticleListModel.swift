import EFDomain
import Foundation
import Observation

/// The list behind the festival sheet's « Articles » section and the generic list screen (FR-032): one page at a
/// time, as `AuthorPageModel`. A failed next page keeps the list; leaving the screen is not a failure.
@MainActor @Observable
public final class ArticleListModel {
    public typealias Failure = ArticleReaderModel.Failure

    /// The first page only; a later page's failure is `moreFailure`.
    public enum State: Equatable {
        case loading
        case loaded
        case failed(Failure)
    }

    /// The one given, then the page's.
    public private(set) var title: String
    public private(set) var articles: [ArticleSummary] = []
    public private(set) var state = State.loading
    public private(set) var hasMore = false
    public private(set) var moreFailure: Failure?
    private let ref: ArticleListRef
    private let source: any ArticleListSource
    private var nextPage = 1
    private var isFetching = false
    private var shown: Set<ArticleKey> = []

    public init(ref: ArticleListRef, title: String, source: any ArticleListSource) {
        self.ref = ref
        self.title = title
        self.source = source
    }

    /// The first three articles: the festival sheet's section.
    public var preview: [ArticleSummary] { Array(articles.prefix(3)) }

    /// More to see than the preview: more than three articles, or a next page.
    public var hasSeeAll: Bool { articles.count > 3 || hasMore }

    /// The page the next request asks for: changes with each page read, even a page of duplicates.
    public var nextPageNumber: Int { nextPage }

    /// The next page is being asked for.
    public var isLoadingMore: Bool { isFetching && state == .loaded }

    public func load() async {
        guard state != .loaded, let list = await fetch() else { return }
        title = list.title
        append(list)
        state = .loaded
    }

    public func loadMore() async {
        guard state == .loaded, hasMore else { return }
        guard let list = await fetch(onFailure: { moreFailure = $0 }) else { return }
        append(list)
    }

    /// Asks again what failed: the first page, or the next one.
    public func retry() async {
        if case .failed = state {
            state = .loading
            await load()
        } else if moreFailure != nil {
            await loadMore()
        }
    }

    /// The only place that asks the source: one request at a time, so no page is skipped or asked twice.
    private func fetch(onFailure: (Failure) -> Void = { _ in }) async -> ArticleList? {
        guard !isFetching else { return nil }
        isFetching = true
        defer { isFetching = false }
        do {
            return try await source.list(ref, page: nextPage)
        } catch {
            if Task.isCancelled || error is CancellationError { return nil }
            let failure = ArticleReaderModel.failure(for: error)
            if nextPage == 1 { state = .failed(failure) } else { onFailure(failure) }
            return nil
        }
    }

    private func append(_ list: ArticleList) {
        articles += list.articles.filter { shown.insert($0.key).inserted }
        hasMore = list.hasMore
        moreFailure = nil
        nextPage += 1
    }
}
