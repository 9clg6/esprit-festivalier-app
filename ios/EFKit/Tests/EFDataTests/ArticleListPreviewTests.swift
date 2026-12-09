import Foundation
import Testing
import EFDomain
import EFData

// STORY-059 (UX E5): the « Articles » section of the festival sheet shows at most 3 cards, then « Tout voir »
// which opens the generic list screen. The section reads the same model as that screen.
// Assumed API (EFData), on ArticleListModel:
//   public var preview: [ArticleSummary]   // the first 3 articles shown, in order (fewer when fewer)
//   public var hasSeeAll: Bool             // more to see than the preview: more than 3 articles, or a next page
// Before the first page: empty and false. An empty list: both empty/false (the section is hidden).

@MainActor private func loaded(_ numbers: [Int], more: Bool = false) async -> ArticleListModel {
    let model = ArticleListModel(
        ref: .festival(slug: "hellfest"), title: "Hellfest",
        source: PagedListSource([1: [.success(listPageOf(numbers, more: more))]]))
    await model.load()
    return model
}

@MainActor @Suite struct ArticleListPreviewTests {
    @Test func theSectionShowsTheFirstThreeInOrder() async {
        let model = await loaded([1, 2, 3, 4, 5])

        #expect(model.preview == [1, 2, 3].map(articleSummary))
        #expect(model.hasSeeAll)
    }

    @Test func threeArticlesAreAllShownWithoutSeeAll() async {
        let model = await loaded([1, 2, 3])

        #expect(model.preview == [1, 2, 3].map(articleSummary))
        #expect(!model.hasSeeAll)
    }

    @Test func aNextPageMeansThereIsMoreToSee() async {
        let model = await loaded([1, 2], more: true)

        #expect(model.preview == [1, 2].map(articleSummary))
        #expect(model.hasSeeAll)
    }

    @Test func anEmptyListHasNothingToShow() async {
        let model = await loaded([])

        #expect(model.preview.isEmpty)
        #expect(!model.hasSeeAll)
    }

    @Test func beforeTheFirstPageThereIsNothingToShow() {
        let model = ArticleListModel(ref: .festival(slug: "hellfest"), title: "Hellfest", source: PagedListSource([:]))

        #expect(model.preview.isEmpty)
        #expect(!model.hasSeeAll)
    }
}
