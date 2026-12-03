import Foundation
import Testing
import EFDomain
import EFData

// STORY-057 review: the author list asks one page at a time, whatever the screen calls and whenever.
// Assumed API and decisions: AuthorPageModelTests.swift. Added here:
// - one request at a time: while a page is being asked for, load(), loadMore() and retry() ask nothing;
// - load() does nothing once the first page is loaded (the screen's task runs again when it comes back);
// - no page is skipped, asked twice or asked without being due: pages asked are 1, 2, 3… in order;
// - a load or a retry ended by cancellation (leaving the screen) leaves the model able to load again.
//   The fake throws URLError(.cancelled) for a cancelled request, as URLSession does.
// Assumed API (EFData): AuthorPageModel.links: [URL] (the profile's), siteURL: URL (the author's page on the
// site, for sharing, known before the list loads).

@MainActor private func model(_ source: any AuthorSource) -> AuthorPageModel {
    AuthorPageModel(author: manoRef, source: source)
}

/// Starts `work`, then waits until the fake holds its request.
@MainActor private func started(
    _ source: GatedAuthorSource, _ work: @escaping @MainActor () async -> Void
) async -> Task<Void, Never> {
    let task = Task { await work() }
    #expect(await source.requestHeld(), "the model never asked the source")
    return task
}

@MainActor @Suite struct AuthorPageModelReentrancyTests {
    @Test func twoOverlappingLoadsAskPageOneOnce() async {
        let source = GatedAuthorSource()
        let model = model(source)
        let first = await started(source) { await model.load() }

        let second = Task { await model.load() }
        let askedMeanwhile = await source.pagesAfterSettling()
        await source.answer(.success(pageOf([1, 2], more: true)))
        await first.value
        await second.value

        #expect(askedMeanwhile == [1])
        #expect(model.articles == [1, 2].map(articleSummary))
        #expect(await source.pages == [1])
    }

    @Test func overlappingLoadsThenLoadMoreAskPagesOneAndTwoNotOneAndThree() async {
        let source = GatedAuthorSource()
        let model = model(source)
        let first = await started(source) { await model.load() }
        let second = Task { await model.load() }
        let early = Task { await model.loadMore() }
        _ = await source.pagesAfterSettling()
        await source.answer(.success(pageOf([1], more: true)))
        await first.value
        await second.value
        await early.value

        let more = await started(source) { await model.loadMore() }
        await source.answer(.success(pageOf([2], more: true)))
        await more.value

        #expect(await source.pages == [1, 2])
        #expect(model.articles == [1, 2].map(articleSummary))
    }

    @Test func aLoadDuringALoadMoreAsksNothing() async {
        let source = GatedAuthorSource()
        let model = model(source)
        let first = await started(source) { await model.load() }
        await source.answer(.success(pageOf([1], more: true)))
        await first.value
        let more = await started(source) { await model.loadMore() }

        await model.load()
        let askedMeanwhile = await source.pagesAfterSettling()
        await source.answer(.success(pageOf([2], more: true)))
        await more.value

        #expect(askedMeanwhile == [1, 2])
        #expect(model.articles == [1, 2].map(articleSummary))
        let third = await started(source) { await model.loadMore() }
        await source.answer(.success(pageOf([3], more: false)))
        await third.value
        #expect(await source.pages == [1, 2, 3])
    }

    @Test func aSecondLoadAfterSuccessAsksNothing() async {
        let source = PagedAuthorSource([1: [.success(pageOf([1, 2], more: true))], 2: [.success(pageOf([3], more: false))]])
        let model = model(source)
        await model.load()

        await model.load()
        #expect(await source.pages == [1], "the second load asks nothing")
        await model.loadMore()

        #expect(await source.pages == [1, 2])
        #expect(model.articles == [1, 2, 3].map(articleSummary))
    }

    @Test func aSecondLoadAfterSuccessKeepsTheListAndTheCount() async {
        let source = PagedAuthorSource([1: [.success(pageOf([1, 2], more: true, count: 9))]])
        let model = model(source)
        await model.load()

        await model.load()

        #expect(await source.pages == [1])
        #expect(model.articles == [1, 2].map(articleSummary))
        #expect(model.articleCount == 9)
        #expect(model.hasMore)
    }

    @Test func aRetryDuringALoadAsksNothing() async {
        let source = GatedAuthorSource()
        let model = model(source)
        let first = await started(source) { await model.load() }

        await model.retry()
        let askedMeanwhile = await source.pagesAfterSettling()
        await source.answer(.success(pageOf([1], more: false)))
        await first.value

        #expect(askedMeanwhile == [1])
        #expect(model.state == .loaded)
    }

    // MARK: - Cancellation, then the screen comes back

    @Test func aLoadAfterACancelledLoadAsksPageOneAgain() async {
        let source = GatedAuthorSource()
        let model = model(source)
        let leaving = await started(source) { await model.load() }
        leaving.cancel()
        await leaving.value
        #expect(model.state == .loading, "a cancellation is not a failure")

        let back = await started(source) { await model.load() }
        await source.answer(.success(pageOf([1, 2], more: false)))
        await back.value

        #expect(model.state == .loaded)
        #expect(model.articles == [1, 2].map(articleSummary))
        #expect(await source.pages == [1, 1])
    }

    @Test func aLoadAfterACancelledRetryWorks() async {
        let source = GatedAuthorSource()
        let model = model(source)
        let first = await started(source) { await model.load() }
        await source.answer(.failure(noNetwork))
        await first.value
        #expect(model.state == .failed(.offline))
        let retrying = await started(source) { await model.retry() }
        retrying.cancel()
        await retrying.value
        #expect(model.state != .failed(.unreadable), "a cancellation is not a failure")

        let back = await started(source) { await model.load() }
        await source.answer(.success(pageOf([1], more: false)))
        await back.value

        #expect(model.state == .loaded)
        #expect(model.articles == [articleSummary(1)])
        #expect(await source.pages == [1, 1, 1])
    }

    @Test func aLoadMoreAfterACancelledLoadMoreAsksTheSamePageAgain() async {
        let source = GatedAuthorSource()
        let model = model(source)
        let first = await started(source) { await model.load() }
        await source.answer(.success(pageOf([1], more: true)))
        await first.value
        let leaving = await started(source) { await model.loadMore() }
        leaving.cancel()
        await leaving.value

        let back = await started(source) { await model.loadMore() }
        await source.answer(.success(pageOf([2], more: false)))
        await back.value

        #expect(await source.pages == [1, 2, 2])
        #expect(model.articles == [1, 2].map(articleSummary))
        #expect(model.moreFailure == nil)
    }

    // MARK: - Sharing and links

    @Test func theSiteAddressOfTheAuthorIsKnownBeforeTheListLoads() {
        let model = model(PagedAuthorSource([:]))

        #expect(model.siteURL == URL(string: "https://esprit-festivalier.fr/author/mano-le-bris/"))
        #expect(model.links.isEmpty)
    }

    @Test func theLinksComeFromTheFirstPage() async {
        let instagram = URL(string: "https://www.instagram.com/manoverso")!
        let model = model(PagedAuthorSource([1: [.success(pageOf([1], more: false, links: [instagram]))]]))

        await model.load()

        #expect(model.links == [instagram])
        #expect(model.siteURL == URL(string: "https://esprit-festivalier.fr/author/mano-le-bris/"))
    }

    @Test func aFailedFirstPageShowsNoLinksAndKeepsTheShareAddress() async {
        let model = model(PagedAuthorSource([1: [.failure(noNetwork)]]))

        await model.load()

        #expect(model.links.isEmpty)
        #expect(model.siteURL == URL(string: "https://esprit-festivalier.fr/author/mano-le-bris/"))
    }
}
