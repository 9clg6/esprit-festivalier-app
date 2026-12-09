import Foundation
import Testing
import EFDomain
import EFData

// STORY-059 (FR-032, ADR-007 "native content, template guard"): the list pages of the site read with the
// author page's card reader. Structure of the four pages and fixtures: ArticleListTestSupport.swift.
// Assumed API:
//   EFDomain: struct ArticleList: Sendable, Hashable { title: String; articles: [ArticleSummary]; hasMore: Bool;
//     init(title:articles:hasMore:) }, protocol ArticleListSource: Sendable { func list(_ ref: ArticleListRef,
//     page: Int) async throws -> ArticleList }.
//   EFData: struct SitePageArticleListSource: ArticleListSource { init(template: SiteTemplate = .v1,
//     load: @Sendable (URL) async throws -> (Data, URLResponse) = SitePageArticleContentSource.loadFromSite) }.
// Decisions pinned: the title is the page's first h1 (`main#contenu`); `hasMore` is the page's `a[rel=next]`;
// a page with its title and no card is an empty list (not an error); a page without `main#contenu` or title, or
// whose `article` elements are no `article.card` (template changed), is `ArticleContentError.unreadable`:
// a changed template must show, not an empty list. Errors are those of the other page sources.

@Suite struct SitePageArticleListSourceTests {
    @Test(arguments: ListFixture.all)
    func eachPageTypeGivesItsTitleAndItsCardsInOrder(_ fixture: ListFixture) async throws {
        let list = try await listSource(serving: fixture.data()).list(fixture.ref, page: 1)

        #expect(list.title == fixture.title)
        #expect(list.articles.map(\.key.rawValue) == fixture.keys)
        #expect(list.hasMore == fixture.hasMore)
    }

    @Test(arguments: ListFixture.all)
    func everyCardIsAnArticleOfTheSiteWithATitleAndAnImage(_ fixture: ListFixture) async throws {
        let list = try await listSource(serving: fixture.data()).list(fixture.ref, page: 1)

        for card in list.articles {
            #expect(SiteLink(url: card.url) == .article(card.key), "\(card.title)")
            #expect(!card.title.isEmpty)
            #expect(card.imageURL?.host() == "esprit-festivalier.fr", "\(card.title)")
            #expect(card.category != nil && card.author != nil && card.publishedAt != nil, "\(card.title)")
        }
    }

    @Test func aFestivalCardKeepsEveryPartOfTheCard() async throws {
        let list = try await listSource(serving: ListFixture.festival.data()).list(ListFixture.festival.ref, page: 1)

        let card = try #require(list.articles.first)
        #expect(card.url.absoluteString == "https://esprit-festivalier.fr/terres-du-son-2027-orelsan-vald-et-christophe-mae-en-tetes-d-affiche-10672/")
        #expect(card.title == "Terres du Son 2027 : Orelsan, Vald et Christophe Maé en têtes d'affiche", "entities decoded")
        #expect(card.category == .programmation)
        #expect(card.author == "Jules Deloison")
        #expect(card.authorSlug == "jules-deloison")
        #expect(card.publishedAt == ISO8601DateFormatter().date(from: "2026-11-24T16:28:00Z"))
        #expect(card.imageURL?.absoluteString == "https://esprit-festivalier.fr/media/2026/11/festival-terres-du-son-2024-une-experience-musicale-et-eco-r-fc3c4bd9.png")
        #expect(list.articles.map(\.category) == [.programmation, .liveReport, .liveReport, .programmation])
    }

    @Test func anArtistPageHoldsOnlyItsArticlesNotItsPills() async throws {
        let list = try await listSource(serving: ListFixture.artist.data()).list(ListFixture.artist.ref, page: 1)

        #expect(list.articles.count == 3, "the « Souvent à l'affiche avec » links are no articles")
    }

    @Test func theSideItemsOfATagPageAreNotItsArticles() async throws {
        let list = try await listSource(serving: ListFixture.tag.data()).list(ListFixture.tag.ref, page: 1)

        #expect(!list.articles.map(\.key.rawValue).contains("10690"), "« À la une » is not the list")
        #expect(list.articles.count == 3)
    }

    // MARK: - Addresses

    @Test(arguments: [
        (ArticleListRef.festival(slug: "terres-du-son"), 1, "https://esprit-festivalier.fr/festival/terres-du-son/"),
        (.artist(slug: "orelsan"), 1, "https://esprit-festivalier.fr/artiste/orelsan/"),
        (.tag(slug: "terres-du-son"), 1, "https://esprit-festivalier.fr/tag/terres-du-son/"),
        (.category(slug: "programmation"), 2, "https://esprit-festivalier.fr/category/programmation/page/2/")
    ])
    func theSourceAsksTheAddressOfThePage(_ ref: ArticleListRef, _ page: Int, _ address: String) async throws {
        let log = AddressLog()

        _ = try await listSource(serving: ListFixture.category.data(), log: log).list(ref, page: page)

        #expect(await log.urls.map(\.absoluteString) == [address])
    }

    @Test func aRefWithoutAnAddressAsksNothingAndIsNotFound() async {
        let log = AddressLog()

        await #expect(throws: (any Error).self) {
            try await listSource(serving: Data(), log: log).list(.festival(slug: "terres-du-son"), page: 2)
        }
        #expect(await log.urls.isEmpty)
    }

    // MARK: - Empty, broken

    @Test func aPageWithATitleAndNoCardIsAnEmptyList() async throws {
        let list = try await listSource(serving: listPage(cards: [])).list(.tag(slug: "terres-du-son"), page: 1)

        #expect(list.title == "Terres du Son")
        #expect(list.articles.isEmpty)
        #expect(!list.hasMore)
    }

    @Test func aPageWithoutItsMainRegionIsUnreadable() async {
        let page = listPage(cards: [listCard("/a-1/", "Un")], main: false)

        await #expect(throws: ArticleContentError.unreadable) {
            try await listSource(serving: page).list(.tag(slug: "x"), page: 1)
        }
    }

    @Test func aPageWithoutATitleIsUnreadable() async {
        let page = listPage(title: nil, cards: [listCard("/a-1/", "Un")])

        await #expect(throws: ArticleContentError.unreadable) {
            try await listSource(serving: page).list(.tag(slug: "x"), page: 1)
        }
    }

    @Test func articlesThatAreNoCardsMeanTheTemplateChangedNotAnEmptyList() async {
        let tiles = listCard("/a-1/", "Un").replacingOccurrences(of: "class=\"card card-row\"", with: "class=\"tile\"")

        await #expect(throws: ArticleContentError.unreadable) {
            try await listSource(serving: listPage(cards: [tiles])).list(.tag(slug: "x"), page: 1)
        }
    }

    @Test func notHTMLIsUnreadable() async {
        await #expect(throws: ArticleContentError.unreadable) {
            try await listSource(serving: Data([0xFF, 0xD8, 0x00])).list(.tag(slug: "x"), page: 1)
        }
    }

    @Test func aPageTheSiteRefusesKeepsItsStatus() async {
        for status in [404, 500] {
            await #expect(throws: ArticleContentError.httpStatus(status)) {
                try await listSource(serving: Data(), status: status).list(.tag(slug: "x"), page: 1)
            }
        }
    }

    @Test func noNetworkIsTheNetworkError() async {
        let source = SitePageArticleListSource(load: { _ in throw URLError(.notConnectedToInternet) })

        await #expect(throws: URLError(.notConnectedToInternet)) { try await source.list(.tag(slug: "x"), page: 1) }
    }

    @Test func aCardWithoutAnArticleAddressIsLeftOut() async throws {
        let page = listPage(cards: [listCard("/category/actu/", "Une rubrique"), listCard("/a-5/", "Cinq")])

        let list = try await listSource(serving: page).list(.tag(slug: "x"), page: 1)

        #expect(list.articles.map(\.title) == ["Cinq"])
    }
}
