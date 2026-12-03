import Foundation
import Testing
import EFDomain
import EFData

// STORY-057 (FR-029, ADR-007 "2. Auteurs"): the author page is read from the site. Fixtures and helpers:
// AuthorPageTestSupport.swift.
// Assumed API:
//   EFDomain: ArticleSummary gains category: Article.Category?, author: String?, publishedAt: Date?,
//             imageURL: URL? (all nil by default in the init; ArticleSummaryTests);
//             protocol AuthorSource: Sendable { func author(slug: String, page: Int) async throws -> AuthorProfile }
//             struct AuthorProfile: Sendable, Codable, Hashable { slug, name, avatarURL: URL?, bio: String?,
//               links: [URL], articleCount: Int?, articles: [ArticleSummary], hasMore: Bool;
//               init(slug:name:avatarURL:bio:links:articleCount:articles:hasMore:) }
//   EFData: SitePageAuthorSource(template: SiteTemplate = .v1,
//             load: @Sendable (URL) async throws -> (Data, URLResponse) = SitePageArticleContentSource.loadFromSite)
//           SiteTemplate.authorHead: String ("author-head"), next to the existing `card`, `avatar`.
// Decisions pinned here:
// - page 1 is /author/<slug>/, page N is /author/<slug>/page/N/; pages count from 1;
// - name = div.author-head h1; photo = its img.avatar (absolute address), none for the initials avatar;
//   articleCount = the number in p.page-sub ("39 articles"), nil when there is none; links = the http(s)
//   links of the head; bio = nil (the page has none, the article's author box has it);
// - a card also gives category (a.cat text), author (p.meta first link text), publishedAt (time[datetime]),
//   imageURL (img.thumb src, absolute, site only, no ?w=); a missing part is nil, the article is kept;
// - a page beyond the last (the site answers 404) = ArticleContentError.httpStatus(404);
// - articles = the article.card cards of the list only (not the side items), in page order, titles
//   decoded, a card that does not lead to an article is skipped; hasMore = there is an a[rel=next];
// - no head or no name (a changed template, a truncated page) = ArticleContentError.unreadable; no crash;
// - same errors as SitePageArticleContentSource.

@Suite struct SitePageAuthorSourceTests {
    @Test func aPhotoAuthorPageGivesTheHeadAndTheCards() async throws {
        let profile = try await authorProfile(try AuthorPage.marloPage1(), slug: "marlo-kerleroux")

        #expect(profile.slug == "marlo-kerleroux")
        #expect(profile.name == "Marlo Kerleroux")
        #expect(profile.avatarURL == site("/_avatar/020a6dd1c75a1c7b56c0752a0f393cb0.jpg"))
        #expect(profile.articleCount == 39)
        #expect(profile.bio == nil)
        #expect(profile.links == [URL(string: "https://www.instagram.com/marlokerleroux")!])
        #expect(profile.articles.map(\.key) == AuthorPage.marloKeys)
        #expect(profile.hasMore)
    }

    @Test func aCardGivesItsAddressAndItsDecodedTitle() async throws {
        let profile = try await authorProfile(try AuthorPage.marloPage1(), slug: "marlo-kerleroux")
        let first = try #require(profile.articles.first)

        #expect(first.key == ArticleKey(rawValue: "10556"))
        #expect(first.url == site("/les-festivals-peuvent-ils-encore-etre-politiques-10556/"))
        #expect(first.title == "Les festivals peuvent-ils encore être politiques ?")
    }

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

    @Test func aCardThatDoesNotLeadToAnArticleIsSkipped() async throws {
        let cards = [
            AuthorPage.card("/festival/terres-du-son/", "Une fiche festival"),
            AuthorPage.card("/un-article-10001/", "Un article"),
            AuthorPage.card("https://example.com/autre-10002/", "Un autre site")
        ]

        let profile = try await authorProfile(AuthorPage.page(cards: cards))

        #expect(profile.articles.map(\.key) == [ArticleKey(rawValue: "10001")])
    }

    @Test func aCardWithoutATitleIsSkipped() async throws {
        let bare = "<article class=\"card\"><a class=\"card-media\" href=\"/un-article-10003/\"></a></article>"

        let profile = try await authorProfile(AuthorPage.page(cards: [bare, AuthorPage.card("/un-article-10001/", "Un")]))

        #expect(profile.articles.map(\.key) == [ArticleKey(rawValue: "10001")])
    }

    @Test func aHeadLinkThatIsNotWebIsNotKept() async throws {
        let head = """
            <div class="author-head"><div><h1 class="page-title">Chloé Magron</h1>\
            <a href="javascript:alert(1)">x</a><a href="mailto:a@b.fr">m</a>\
            <a class="insta" href="https://www.instagram.com/chloe">i</a></div></div>
            """

        let profile = try await authorProfile(AuthorPage.page(head: head))

        #expect(profile.links == [URL(string: "https://www.instagram.com/chloe")!])
    }

    @Test func theSlugIsTheOneAskedForNotAGuess() async throws {
        let profile = try await authorProfile(AuthorPage.page(), slug: "chloe-magron-2")

        #expect(profile.slug == "chloe-magron-2")
    }

    // MARK: - Changed or truncated page

    @Test func aPageWithoutTheAuthorHeadIsUnreadableNotAnEmptyAuthor() async throws {
        // The template changed: say so (the nightly guard of STORY-060 relies on it), do not show "0 article".
        let data = AuthorPage.page(head: nil, cards: [AuthorPage.card("/un-article-10001/", "Un")])

        await #expect(throws: ArticleContentError.unreadable) { try await authorProfile(data) }
    }

    @Test func anAuthorHeadWithoutNameIsUnreadable() async throws {
        let data = AuthorPage.page(head: "<div class=\"author-head\"><h1 class=\"page-title\"> </h1></div>")

        await #expect(throws: ArticleContentError.unreadable) { try await authorProfile(data) }
    }

    @Test func anEmptyOrNonHTMLBodyIsUnreadable() async throws {
        await #expect(throws: ArticleContentError.unreadable) { try await authorProfile(Data()) }
        await #expect(throws: ArticleContentError.unreadable) { try await authorProfile(Data([0xFF, 0x00, 0xFE, 0x3C])) }
    }

    @Test func aPageCutAnywhereNeverCrashesAndNeverInventsCards() async throws {
        let full = try AuthorPage.marloPage1()
        for length in stride(from: 0, to: full.count, by: 61) {
            do {
                let profile = try await authorProfile(full.prefix(length), slug: "marlo-kerleroux")
                #expect(Set(profile.articles.map(\.key)).isSubset(of: Set(AuthorPage.marloKeys)), "cut at \(length)")
            } catch {
                #expect(error as? ArticleContentError == .unreadable, "cut at \(length): \(error)")
            }
        }
    }

    @Test func aPageCutBeforeTheHeadIsUnreadable() async throws {
        let full = try AuthorPage.marloPage1()
        let headStart = try #require(full.range(of: Data("author-head".utf8)))
        let cut = full.prefix(headStart.lowerBound)

        await #expect(throws: ArticleContentError.unreadable) { try await authorProfile(cut, slug: "marlo-kerleroux") }
    }

    // MARK: - Template markers (SiteTemplate)

    @Test func theCardMarkerComesFromTheTemplate() async throws {
        var template = SiteTemplate.v1
        template.card = "tile"
        let tile = AuthorPage.card("/un-article-10001/", "Un").replacingOccurrences(of: "card card-row", with: "tile")

        let profile = try await authorProfile(AuthorPage.page(cards: [tile]), template: template)
        let withV1 = try await authorProfile(AuthorPage.page(cards: [tile]))

        #expect(profile.articles.map(\.key) == [ArticleKey(rawValue: "10001")])
        #expect(withV1.articles.isEmpty)
    }

    @Test func theHeadMarkerComesFromTheTemplate() async throws {
        var template = SiteTemplate.v1
        template.authorHead = "writer-head"
        let head = AuthorPage.defaultHead.replacingOccurrences(of: "author-head", with: "writer-head")

        let profile = try await authorProfile(AuthorPage.page(head: head), template: template)

        #expect(profile.name == "Chloé Magron")
        await #expect(throws: ArticleContentError.unreadable) {
            try await authorProfile(AuthorPage.page(head: head))
        }
    }

    // MARK: - Shared card reader (FR-032, STORY-059)

    @Test func theCardOfAnAuthorListIsReadLikeARelatedCardOfAnArticle() async throws {
        let card = AuthorPage.card("/un-article-10001/", "Un &#39;titre&#39;", heading: "h3")
        let related = "<section class=\"related\">\(card)</section>"
        let article = try await blocksAndRelated(related)

        let profile = try await authorProfile(AuthorPage.page(cards: [card]))

        #expect(article.related == profile.articles)
        #expect(profile.articles.first?.category == .actu)
        #expect(profile.articles.first?.author == "Chloé Magron")
        #expect(profile.articles.first?.publishedAt == isoDate("2026-11-25T09:00:00.000Z"))
        #expect(profile.articles.first?.imageURL == site("/media/a.jpg"))
    }

    private func blocksAndRelated(_ section: String) async throws -> ArticleContent {
        let page = try #require(String(bytes: ArticlePage.page(body: "<p>Texte.</p>"), encoding: .utf8))
            .replacingOccurrences(of: "</article>", with: "\(section)</article>")
        return try await readArticle(Data(page.utf8))
    }
}
