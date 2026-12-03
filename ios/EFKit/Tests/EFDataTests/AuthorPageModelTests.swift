import Foundation
import Testing
import EFDomain
import EFData

// STORY-057 (E16, FR-029): the paginated list behind the author screen. Sources: sprint plan STORY-057
// ("liste paginée", "pagination sur un auteur qui a plusieurs pages"), UX E16, ADR-007 "2. Auteurs"
// (the presentation comes from the article's author box and shows before the list loads).
// Style: ArticleReaderModelTests.
//
// Assumed API (EFData):
//   @MainActor @Observable public final class AuthorPageModel {
//     public enum Failure: Equatable, Sendable { case offline, unreadable }   // as ArticleReaderModel
//     public enum State: Equatable { case loading, loaded, failed(Failure) }  // the first page only
//     public init(author: AuthorRef, source: any AuthorSource)
//     public var name: String                  // the page's, else the AuthorRef's
//     public var avatarURL: URL?               // idem
//     public var bio: String?                  // the page's when it has one, else the AuthorRef's, at once
//     public var articleCount: Int?            // nil until the first page says
//     public private(set) var articles: [ArticleSummary]   // in order, one per article key
//     public private(set) var state: State     // .loading until the first answer; .failed only with nothing shown
//     public var hasMore: Bool                 // false until loaded; then the last page's
//     public private(set) var isLoadingMore: Bool
//     public private(set) var moreFailure: Failure?   // the next page failed: the list stays, "Réessayer" below it
//     public func load() async                 // page 1
//     public func loadMore() async             // the next page; nothing when none, when loading, before the first
//     public func retry() async                // what failed: page 1 (state .failed) or the next page (moreFailure)
//   }
// Decisions pinned: pages count from 1 and are asked one at a time; a failed page is asked again as the
// same page number; a page's cards already shown (same ArticleKey) are not added again, the first copy stays
// in place; a cancelled load (leaving the screen) is not a failure.

@MainActor private func model(_ source: any AuthorSource) -> AuthorPageModel {
    AuthorPageModel(author: manoRef, source: source)
}

@MainActor @Suite struct AuthorPageModelTests {
    // MARK: - Before the list

    @Test func theNamePhotoAndPresentationOfTheArticleShowAtOnce() {
        let model = model(PagedAuthorSource([:]))

        #expect(model.name == "Mano Le Bris")
        #expect(model.avatarURL == manoRef.avatarURL)
        #expect(model.bio == "Reporter bénévole pour Esprit Festivalier")
        #expect(model.articles.isEmpty)
        #expect(model.articleCount == nil)
        #expect(model.state == .loading)
        #expect(!model.hasMore)
        #expect(!model.isLoadingMore)
    }

    @Test func theyStayWhileTheFirstPageLoads() async {
        let source = GatedAuthorSource()
        let model = model(source)

        let loading = Task { await model.load() }
        #expect(await source.requestHeld(), "the model never asked the source")

        #expect(model.state == .loading)
        #expect(model.bio == "Reporter bénévole pour Esprit Festivalier")
        await source.answer(.success(pageOf([1], more: false)))
        await loading.value
    }

    // MARK: - First page

    @Test func theFirstPageShowsTheArticlesAndTheCount() async {
        let source = PagedAuthorSource([1: [.success(pageOf([1, 2, 3], more: true, count: 7))]])
        let model = model(source)

        await model.load()

        #expect(model.state == .loaded)
        #expect(model.articles == [1, 2, 3].map(articleSummary))
        #expect(model.articleCount == 7)
        #expect(model.hasMore)
        #expect(await source.requested.map(\.slug) == ["mano-le-bris"])
        #expect(await source.pages == [1])
    }

    @Test func theAuthorsBioFromTheArticleSurvivesAPageWithoutOne() async {
        let model = model(PagedAuthorSource([1: [.success(pageOf([1], more: false, bio: nil))]]))

        await model.load()

        #expect(model.bio == "Reporter bénévole pour Esprit Festivalier")
    }

    @Test func aBioOnThePageWinsOverTheArticles() async {
        let model = model(PagedAuthorSource([1: [.success(pageOf([1], more: false, bio: "Nouvelle présentation"))]]))

        await model.load()

        #expect(model.bio == "Nouvelle présentation")
    }

    @Test func aSingleShortPageHasNoMoreAndLoadMoreDoesNothing() async {
        let source = PagedAuthorSource([1: [.success(pageOf([1], more: false))]])
        let model = model(source)
        await model.load()

        await model.loadMore()

        #expect(!model.hasMore)
        #expect(await source.pages == [1])
        #expect(model.articles == [articleSummary(1)])
    }

    @Test func anAuthorWithoutArticlesIsLoadedAndEmpty() async {
        let model = model(PagedAuthorSource([1: [.success(pageOf([], more: false, count: 0))]]))

        await model.load()

        #expect(model.state == .loaded)
        #expect(model.articles.isEmpty)
        #expect(model.articleCount == 0)
    }

    // MARK: - Load more

    @Test func loadMoreAsksTheNextPageAndAppends() async {
        let source = PagedAuthorSource([
            1: [.success(pageOf([1, 2], more: true))], 2: [.success(pageOf([3, 4], more: true))],
            3: [.success(pageOf([5], more: false))]
        ])
        let model = model(source)
        await model.load()

        await model.loadMore()
        #expect(model.articles == [1, 2, 3, 4].map(articleSummary))
        #expect(model.hasMore)

        await model.loadMore()
        #expect(model.articles == [1, 2, 3, 4, 5].map(articleSummary))
        #expect(!model.hasMore)
        #expect(await source.pages == [1, 2, 3])
        #expect(!model.isLoadingMore)
    }

    @Test func loadMoreBeforeTheFirstPageDoesNothing() async {
        let source = PagedAuthorSource([1: [.success(pageOf([1], more: true))]])
        let model = model(source)

        await model.loadMore()

        #expect(await source.pages.isEmpty)
        #expect(model.articles.isEmpty)
    }

    @Test func twoLoadMoreAtOnceAskTheSamePageOnce() async {
        // The list's last row appears again while the next page is still loading.
        let source = GatedAuthorSource()
        let model = model(source)
        let first = Task { await model.load() }
        #expect(await source.requestHeld(), "the model never asked the source")
        await source.answer(.success(pageOf([1, 2], more: true)))
        await first.value

        let one = Task { await model.loadMore() }
        #expect(await source.requestHeld(), "the model never asked the source")
        #expect(model.isLoadingMore)
        await model.loadMore()
        await source.answer(.success(pageOf([3], more: false)))
        await one.value

        #expect(await source.pages == [1, 2])
        #expect(model.articles == [1, 2, 3].map(articleSummary))
        #expect(!model.isLoadingMore)
    }

    @Test func theFirstPageStaysOnScreenWhileTheNextOneLoads() async {
        let source = GatedAuthorSource()
        let model = model(source)
        let first = Task { await model.load() }
        #expect(await source.requestHeld(), "the model never asked the source")
        await source.answer(.success(pageOf([1, 2], more: true)))
        await first.value

        let more = Task { await model.loadMore() }
        #expect(await source.requestHeld(), "the model never asked the source")

        #expect(model.state == .loaded)
        #expect(model.articles == [1, 2].map(articleSummary))
        await source.answer(.success(pageOf([3], more: false)))
        await more.value
    }

    // MARK: - No duplicate (article key)

    @Test func anArticleAlreadyShownIsNotAddedAgainWhenThePagesShift() async {
        // A new article published between the two requests pushes 2 onto page 2.
        let source = PagedAuthorSource([
            1: [.success(pageOf([1, 2], more: true))], 2: [.success(pageOf([2, 3], more: false))]
        ])
        let model = model(source)
        await model.load()

        await model.loadMore()

        #expect(model.articles == [1, 2, 3].map(articleSummary))
    }

    @Test func theSameArticleTwiceInAPageIsShownOnce() async {
        let model = model(PagedAuthorSource([1: [.success(pageOf([1, 1, 2], more: false))]]))

        await model.load()

        #expect(model.articles == [1, 2].map(articleSummary))
    }

    @Test func theKeyDecidesNotTheAddress() async {
        let again = ArticleSummary(
            key: ArticleKey(rawValue: "2"), url: URL(string: "https://esprit-festivalier.fr/titre-modifie-2/")!,
            title: "Titre modifié")
        let page2 = AuthorProfile(
            slug: "mano-le-bris", name: "Mano Le Bris", avatarURL: nil, bio: nil, links: [], articleCount: 5,
            articles: [again, articleSummary(3)], hasMore: false)
        let model = model(PagedAuthorSource([1: [.success(pageOf([1, 2], more: true))], 2: [.success(page2)]]))
        await model.load()

        await model.loadMore()

        #expect(model.articles.map(\.key.rawValue) == ["1", "2", "3"])
        #expect(model.articles.dropFirst().first == articleSummary(2), "the copy already shown stays")
    }

    // MARK: - Leaving the screen

    @Test func leavingWhileTheFirstPageLoadsIsNotAFailure() async {
        let source = GatedAuthorSource()
        let model = model(source)
        let loading = Task { await model.load() }
        #expect(await source.requestHeld(), "the model never asked the source")

        loading.cancel()
        await loading.value

        #expect(model.state == .loading)
    }

    @Test func leavingWhileTheNextPageLoadsLeavesNoFailure() async {
        let source = GatedAuthorSource()
        let model = model(source)
        let first = Task { await model.load() }
        #expect(await source.requestHeld(), "the model never asked the source")
        await source.answer(.success(pageOf([1], more: true)))
        await first.value
        let more = Task { await model.loadMore() }
        #expect(await source.requestHeld(), "the model never asked the source")

        more.cancel()
        await more.value

        #expect(model.moreFailure == nil)
        #expect(!model.isLoadingMore)
        #expect(model.articles == [articleSummary(1)])
        #expect(model.hasMore)
    }
}
