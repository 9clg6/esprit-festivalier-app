import EFDomain
import Foundation
import Observation

/// E16: the author's head at once (from the article the reader comes from), then their articles one page at
/// a time (FR-029). A failed next page keeps the list; leaving the screen is not a failure.
@MainActor @Observable
public final class AuthorPageModel {
    public typealias Failure = ArticleReaderModel.Failure

    /// The first page only; a later page's failure is `moreFailure`.
    public enum State: Equatable {
        case loading
        case loaded
        case failed(Failure)
    }

    public private(set) var name: String
    public private(set) var avatarURL: URL?
    public private(set) var bio: String?
    public private(set) var articleCount: Int?
    public private(set) var articles: [ArticleSummary] = []
    public private(set) var state = State.loading
    public private(set) var hasMore = false
    public private(set) var links: [URL] = []
    /// The author's page on the site, for sharing; known before the list loads.
    public let siteURL: URL
    public private(set) var moreFailure: Failure?
    private let slug: String
    private let source: any AuthorSource
    private var nextPage = 1
    private var isFetching = false
    private var shown: Set<ArticleKey> = []

    public init(author: AuthorRef, source: any AuthorSource) {
        slug = author.slug
        name = author.name
        avatarURL = author.avatarURL
        bio = author.bio
        self.source = source
        siteURL = SiteLink.authorAddress(slug: author.slug) ?? URL(string: "https://\(SiteLink.siteHost)/")!
    }

    /// The page the next request asks for: changes with each page read, even a page of duplicates.
    public var nextPageNumber: Int { nextPage }

    /// The next page is being asked for.
    public var isLoadingMore: Bool { isFetching && state == .loaded }

    public func load() async {
        guard state != .loaded, let profile = await fetch() else { return }
        name = profile.name
        avatarURL = profile.avatarURL ?? avatarURL
        bio = profile.bio ?? bio
        articleCount = profile.articleCount
        links = profile.links
        append(profile)
        state = .loaded
    }

    public func loadMore() async {
        guard state == .loaded, hasMore else { return }
        guard let profile = await fetch(onFailure: { moreFailure = $0 }) else { return }
        append(profile)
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
    private func fetch(onFailure: (Failure) -> Void = { _ in }) async -> AuthorProfile? {
        guard !isFetching else { return nil }
        isFetching = true
        defer { isFetching = false }
        do {
            return try await source.author(slug: slug, page: nextPage)
        } catch {
            if Task.isCancelled || error is CancellationError { return nil }
            let failure = ArticleReaderModel.failure(for: error)
            if nextPage == 1 { state = .failed(failure) } else { onFailure(failure) }
            return nil
        }
    }

    private func append(_ profile: AuthorProfile) {
        articles += profile.articles.filter { shown.insert($0.key).inserted }
        hasMore = profile.hasMore
        moreFailure = nil
        nextPage += 1
    }
}
