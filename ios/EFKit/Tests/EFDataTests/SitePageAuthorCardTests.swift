import Foundation
import Testing
import EFDomain
import EFData

// STORY-057: what a card and the author head give (assumed API and decisions: SitePageAuthorSourceTests.swift).
// Added by the review: ArticleSummary.authorSlug, read from the card's /author/<slug>/ link through SiteLink
// (nil when the link is not an author page of the site; the name does not give the slug); the links of the
// head are external addresses only (SiteLink .external): a host, no user info, no duplicate, order kept.

@Suite struct SitePageAuthorCardTests {
    @Test func aCardGivesItsCategoryAuthorDateAndImage() async throws {
        let profile = try await authorProfile(try AuthorPage.marloPage1(), slug: "marlo-kerleroux")

        #expect(profile.articles.map(\.category) == [.decryptage, .programmation, .actu])
        #expect(profile.articles.map(\.author) == Array(repeating: "Marlo Kerleroux", count: 3))
        #expect(profile.articles.map(\.publishedAt) == [
            isoDate("2026-11-25T08:00:00.000Z"), isoDate("2026-11-13T12:30:00.000Z"),
            isoDate("2026-11-08T08:00:00.000Z")
        ])
        #expect(profile.articles.first?.imageURL == site("/media/2026/10/260823-cv2026-c.brule-4-062dd4f9.jpg"))
        #expect(profile.articles.map(\.imageURL).allSatisfy { $0?.scheme == "https" && $0?.query == nil })
    }

    @Test func aCardGivesTheSlugOfItsAuthorFromTheLinkNotFromTheName() async throws {
        let card = AuthorPage.card(
            "/un-article-10001/", "Un", author: "Sébastien Martinez Cerisier", authorPath: "/author/sebastien-martinez/")

        let article = try #require(try await authorProfile(AuthorPage.page(cards: [card])).articles.first)

        #expect(article.author == "Sébastien Martinez Cerisier")
        #expect(article.authorSlug == "sebastien-martinez")
    }

    @Test func theRealCardsGiveTheirAuthorSlug() async throws {
        let marlo = try await authorProfile(try AuthorPage.marloPage1(), slug: "marlo-kerleroux")
        let mano = try await authorProfile(try ArticlePage.authorPage(), slug: "mano-le-bris")

        #expect(marlo.articles.map(\.authorSlug) == Array(repeating: "marlo-kerleroux", count: 3))
        #expect(mano.articles.map(\.authorSlug) == ["mano-le-bris"])
    }

    @Test(arguments: [
        "/festival/terres-du-son/", "https://example.com/author/chloe-magron/", "/author/", "/author/a/page/2/",
        "mailto:chloe@example.com"
    ])
    func aCardAuthorLinkThatIsNotAnAuthorPageOfTheSiteGivesNoSlug(_ path: String) async throws {
        let card = AuthorPage.card("/un-article-10001/", "Un", authorPath: path)

        let article = try #require(try await authorProfile(AuthorPage.page(cards: [card])).articles.first)

        #expect(article.authorSlug == nil, "\(path)")
        #expect(article.author == "Chloé Magron", "the name stays")
    }

    @Test func anAuthorLinkInTheOtherAddressFormsOfTheSiteIsReadThroughSiteLink() async throws {
        let card = AuthorPage.card(
            "/un-article-10001/", "Un", authorPath: "http://www.esprit-festivalier.fr/author/chloe-magron/")

        let article = try #require(try await authorProfile(AuthorPage.page(cards: [card])).articles.first)

        #expect(article.authorSlug == "chloe-magron")
    }

    @Test func aCardWithoutAnAuthorLinkHasNoSlug() async throws {
        let card = AuthorPage.card("/un-article-10001/", "Un", authorPath: nil)

        let article = try #require(try await authorProfile(AuthorPage.page(cards: [card])).articles.first)

        #expect(article.authorSlug == nil)
        #expect(article.author == "Chloé Magron")
    }

    @Test func theLiveReportLabelIsKeptAsTheSiteWritesIt() async throws {
        let profile = try await authorProfile(try ArticlePage.authorPage(), slug: "mano-le-bris")

        #expect(profile.articles.first?.category == .liveReport)
        #expect(profile.articles.first?.author == "Mano Le Bris")
        #expect(profile.articles.first?.publishedAt == isoDate("2026-11-25T09:01:49.034Z"))
    }

    @Test func theImageHasNoSizeSoThatSiteImageCanAddItsOwn() async throws {
        let card = AuthorPage.card("/un-article-10001/", "Un", image: "/media/a.jpg?w=480")

        let profile = try await authorProfile(AuthorPage.page(cards: [card]))

        #expect(profile.articles.first?.imageURL == site("/media/a.jpg"))
    }

    @Test func anImageOfAnotherSiteIsNotKept() async throws {
        let card = AuthorPage.card("/un-article-10001/", "Un", image: "https://example.com/a.jpg")

        let profile = try await authorProfile(AuthorPage.page(cards: [card]))

        #expect(profile.articles.map(\.key) == [ArticleKey(rawValue: "10001")])
        #expect(profile.articles.first?.imageURL == nil)
    }

    @Test func aCardMissingAPartKeepsTheArticleWithNilForThatPart() async throws {
        let cards = [
            AuthorPage.card("/a-10001/", "Sans catégorie", category: nil),
            AuthorPage.card("/b-10002/", "Sans auteur", author: nil),
            AuthorPage.card("/c-10003/", "Sans date", time: nil),
            AuthorPage.card("/d-10004/", "Sans image", image: nil),
            AuthorPage.card("/e-10005/", "Date illisible", time: "hier")
        ]

        let found = try await authorProfile(AuthorPage.page(cards: cards)).articles

        #expect(found.map(\.key.rawValue) == ["10001", "10002", "10003", "10004", "10005"])
        #expect(found[0].category == nil && found[0].author != nil && found[0].publishedAt != nil)
        #expect(found[1].author == nil && found[1].category != nil)
        #expect(found[2].publishedAt == nil && found[2].author != nil)
        #expect(found[3].imageURL == nil && found[3].publishedAt != nil)
        #expect(found[4].publishedAt == nil)
    }

    @Test func aQuoteEntityInATitleIsDecoded() async throws {
        let profile = try await authorProfile(try ArticlePage.authorPage(), slug: "mano-le-bris")

        #expect(profile.articles.first?.title
            == "« Je le connais de nom mais j'ai jamais écouté » à Nantes, Orelsan séduit même les novices")
    }

    @Test func anAuthorWithoutPhotoShowsNoAddressAndTheSingularCountIsRead() async throws {
        let profile = try await authorProfile(try ArticlePage.authorPage(), slug: "mano-le-bris")

        #expect(profile.name == "Mano Le Bris")
        #expect(profile.avatarURL == nil, "initials avatar")
        #expect(profile.articleCount == 1)
        #expect(profile.links.isEmpty)
        #expect(profile.articles.map(\.key) == [ArticleKey(rawValue: "10675")])
    }

    @Test func theSideItemsAreNotTheAuthorsArticles() async throws {
        // The real page lists 5 articles of the front page next to the 1 article of the author.
        let profile = try await authorProfile(try ArticlePage.authorPage(), slug: "mano-le-bris")

        #expect(profile.articles.count == 1)
    }

    @Test func aSinglePageHasNoMore() async throws {
        let profile = try await authorProfile(try ArticlePage.authorPage(), slug: "mano-le-bris")

        #expect(!profile.hasMore)
    }

    // MARK: - Pagination

    @Test func pageOneIsTheAuthorAddressAndLaterPagesAddPageAndNumber() async throws {
        let log = AddressLog()
        let source = authorSource(serving: AuthorPage.page(), log: log)

        _ = try await source.author(slug: "marlo-kerleroux", page: 1)
        _ = try await source.author(slug: "marlo-kerleroux", page: 2)
        _ = try await source.author(slug: "marlo-kerleroux", page: 14)

        #expect(await log.urls == [
            site("/author/marlo-kerleroux/"), site("/author/marlo-kerleroux/page/2/"),
            site("/author/marlo-kerleroux/page/14/")
        ])
    }

    @Test func aMiddlePageHasMoreAndKeepsItsOwnCards() async throws {
        let profile = try await authorProfile(try AuthorPage.marloPage2(), slug: "marlo-kerleroux", page: 2)

        #expect(profile.name == "Marlo Kerleroux")
        #expect(profile.articleCount == 39, "the total, not the cards of the page")
        #expect(profile.articles.map(\.key) == AuthorPage.marloPage2Keys)
        #expect(profile.hasMore)
    }

    @Test func theLastPageHasNoMoreEvenWithAPreviousLink() async throws {
        let pagination = """
            <a href="/author/chloe-magron/page/3/" rel="prev">‹ Précédent</a>\
            <a href="/author/chloe-magron/page/3/">3</a><span class="current" aria-current="page">4</span>\
            <span class="pages-total">Page 4 sur 4</span>
            """
        let data = AuthorPage.page(cards: [AuthorPage.card("/un-article-10001/", "Un")], pagination: pagination)

        let profile = try await authorProfile(data, page: 4)

        #expect(!profile.hasMore)
        #expect(profile.articles.count == 1)
    }

    @Test func pageNumbersAloneDoNotMeanThereIsAnotherPage() async throws {
        let pagination = "<a href=\"/author/chloe-magron/page/3/\">3</a>"

        let profile = try await authorProfile(AuthorPage.page(pagination: pagination), page: 2)

        #expect(!profile.hasMore)
    }

    @Test func aNextLinkIsEnoughWhateverItsText() async throws {
        let profile = try await authorProfile(AuthorPage.page(pagination: AuthorPage.next))

        #expect(profile.hasMore)
    }

    // MARK: - Tolerance

    @Test func anAuthorWithoutArticlesIsAnEmptyListNotAnError() async throws {
        let profile = try await authorProfile(AuthorPage.page())

        #expect(profile.name == "Chloé Magron")
        #expect(profile.articles.isEmpty)
        #expect(!profile.hasMore)
    }

    @Test func aCountThatIsNotANumberIsUnknownNotAFailure() async throws {
        let head = AuthorPage.defaultHead.replacingOccurrences(of: "12 articles", with: "Beaucoup d'articles")

        let profile = try await authorProfile(AuthorPage.page(head: head))

        #expect(profile.articleCount == nil)
        #expect(profile.name == "Chloé Magron")
    }

    @Test func onlyExternalAddressesAreKeptAsLinksOfTheAuthor() async throws {
        let head = """
            <div class="author-head"><div><h1 class="page-title">Chloé Magron</h1>\
            <a href="https://www.instagram.com/chloe">1</a>\
            <a href="/festival/terres-du-son/">festival</a><a href="https://esprit-festivalier.fr/">site</a>\
            <a href="/author/chloe-magron/">self</a><a href="https:foo">no host</a><a href="https://">empty</a>\
            <a href="https:///a">three slashes</a><a href="https://instagram.com@evil.example/">user info</a>\
            <a href="https://user:secret@example.org/x">password</a>\
            <a href="https://www.instagram.com/chloe">again</a><a href="https://example.org/x">2</a>\
            <a href="http://example.org/y">3</a><a href="https://example.org/x">once more</a></div></div>
            """

        let profile = try await authorProfile(AuthorPage.page(head: head))

        #expect(profile.links.map(\.absoluteString) == [
            "https://www.instagram.com/chloe", "https://example.org/x", "http://example.org/y"
        ])
    }

    // MARK: - Sponsored mark (span.sponsored-tag, « Collaboration commerciale » on the live site)

    private func sponsorship(of cards: [String], template: SiteTemplate = .v1) async throws -> [Bool] {
        try await authorProfile(AuthorPage.page(cards: cards), template: template).articles.map { $0.isSponsored == true }
    }

    @Test func aCardWithTheMarkIsSponsoredAndOneWithoutIsNot() async throws {
        let found = try await sponsorship(of: [
            AuthorPage.card("/a-10001/", "Marquée", sponsored: true), AuthorPage.card("/b-10002/", "Libre")
        ])

        #expect(found == [true, false])
    }

    @Test func aMarkOnOneCardNeverSpreadsToItsNeighbours() async throws {
        let cards = [
            AuthorPage.card("/a-10001/", "Avant"), AuthorPage.card("/b-10002/", "Marquée", sponsored: true),
            AuthorPage.card("/c-10003/", "Après"), AuthorPage.card("/d-10004/", "Marquée aussi", sponsored: true),
            AuthorPage.card("/e-10005/", "Dernière")
        ]

        #expect(try await sponsorship(of: cards) == [false, true, false, true, false])
    }

    @Test func aMarkOutsideTheCardsDoesNotMakeThemSponsored() async throws {
        let page = String(bytes: AuthorPage.page(cards: [AuthorPage.card("/a-10001/", "Libre")]), encoding: .utf8)?
            .replacingOccurrences(
                of: "<div class=\"side-item\">", with: "<div class=\"side-item\"><span class=\"sponsored-tag\">x</span>")
        let profile = try await authorProfile(Data(try #require(page).utf8))

        #expect(profile.articles.map { $0.isSponsored == true } == [false])
    }

    @Test func theMarkOfTheCardComesFromTheTemplate() async throws {
        var template = SiteTemplate.v1
        template.sponsored = "promo"
        let card = AuthorPage.card("/a-10001/", "Marquée", sponsored: true)
            .replacingOccurrences(of: "sponsored-tag", with: "promo")

        #expect(try await sponsorship(of: [card], template: template) == [true])
        #expect(try await sponsorship(of: [card]) == [false])
    }

    @Test func theRealCardsOfMarloAreNotSponsored() async throws {
        let profile = try await authorProfile(try AuthorPage.marloPage1(), slug: "marlo-kerleroux")

        #expect(profile.articles.count == 3)
        #expect(profile.articles.allSatisfy { $0.isSponsored != true })
    }

    @Test func aRelatedCardIsReadLikeAListCardForTheMark() async throws {
        let cards = [
            AuthorPage.card("/a-10001/", "Marquée", heading: "h3", sponsored: true),
            AuthorPage.card("/b-10002/", "Libre", heading: "h3")
        ]
        let page = try #require(String(bytes: ArticlePage.page(body: "<p>Texte.</p>"), encoding: .utf8))
            .replacingOccurrences(of: "</article>", with: "<section class=\"related\">\(cards.joined())</section></article>")

        let related = try await readArticle(Data(page.utf8)).related

        #expect(related.map { $0.isSponsored == true } == [true, false])
        #expect(related == (try await authorProfile(AuthorPage.page(cards: cards)).articles))
    }
}
