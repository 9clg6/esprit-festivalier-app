import Foundation
import Testing
import EFDomain
import EFData

// STORY-057 (E16 review fixes): `AuthorPageModel.nextPageNumber` is the page the next request asks for.
// It moves on with each page read, even one made only of articles already shown (the list then grows by
// nothing and the following loadMore asks the page after it, not the same page again); a failed or
// cancelled page does not move it.
// Assumed API (EFData): public var nextPageNumber: Int { get } (1 before the first page).

@MainActor private func model(_ source: any AuthorSource) -> AuthorPageModel {
    AuthorPageModel(author: manoRef, source: source)
}

@MainActor @Suite struct AuthorPageNumberTests {
    @Test func theNumberStartsAtOneAndMovesOnWithEachPage() async {
        let source = PagedAuthorSource([
            1: [.success(pageOf([1], more: true))], 2: [.success(pageOf([2], more: true))],
            3: [.success(pageOf([3], more: false))]
        ])
        let model = model(source)
        #expect(model.nextPageNumber == 1)

        await model.load()
        #expect(model.nextPageNumber == 2)
        await model.loadMore()
        #expect(model.nextPageNumber == 3)
        await model.loadMore()
        #expect(model.nextPageNumber == 4)
    }

    @Test func aPageOfOnlyShownArticlesAddsNothingButMovesOn() async {
        let source = PagedAuthorSource([
            1: [.success(pageOf([1, 2], more: true))], 2: [.success(pageOf([2, 1], more: true))],
            3: [.success(pageOf([3], more: false))]
        ])
        let model = model(source)
        await model.load()

        await model.loadMore()

        #expect(model.articles == [1, 2].map(articleSummary))
        #expect(model.nextPageNumber == 3)
        #expect(model.hasMore)
        #expect(model.moreFailure == nil)
    }

    @Test func theLoadMoreAfterAPageOfDuplicatesAsksThePageAfterIt() async {
        let source = PagedAuthorSource([
            1: [.success(pageOf([1, 2], more: true))], 2: [.success(pageOf([2, 1], more: true))],
            3: [.success(pageOf([3], more: false))]
        ])
        let model = model(source)
        await model.load()
        await model.loadMore()

        await model.loadMore()

        #expect(await source.pages == [1, 2, 3])
        #expect(model.articles == [1, 2, 3].map(articleSummary))
        #expect(model.nextPageNumber == 4)
        #expect(!model.hasMore)
    }

    @Test func aFailedNextPageDoesNotMoveTheNumber() async {
        let source = PagedAuthorSource([1: [.success(pageOf([1], more: true))], 2: [.failure(noNetwork)]])
        let model = model(source)
        await model.load()

        await model.loadMore()

        #expect(model.nextPageNumber == 2)
        await model.retry()
        #expect(model.nextPageNumber == 2)
        #expect(await source.pages == [1, 2, 2])
    }

    @Test func aFailedFirstPageDoesNotMoveTheNumber() async {
        let model = model(PagedAuthorSource([1: [.failure(noNetwork)]]))

        await model.load()

        #expect(model.nextPageNumber == 1)
    }

    @Test func aCancelledPageDoesNotMoveTheNumber() async {
        let source = GatedAuthorSource()
        let model = model(source)
        let loading = Task { await model.load() }
        #expect(await source.requestHeld(), "the model never asked the source")

        loading.cancel()
        await loading.value

        #expect(model.nextPageNumber == 1)
    }
}
