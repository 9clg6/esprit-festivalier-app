import Foundation
import EFDomain
import EFData

// Shared by the author specs (STORY-057, FR-029, ADR-007 "2. Auteurs").
// Fixtures (Tests/EFDataTests/Fixtures), fetched from https://esprit-festivalier.fr:
// - author-mano-le-bris.html (2026-11-25): one author, one article, no pagination, initials avatar;
// - author-marlo-kerleroux.html and author-marlo-kerleroux-page-2.html (2026-12-03): trimmed to the head,
//   3 of the 10 cards, the pagination and one side item. The real author has 39 articles over 4 pages:
//   page 1 is /author/marlo-kerleroux/ (a[rel=next] to page/2/), page 2 is /author/marlo-kerleroux/page/2/
//   (a[rel=prev] and a[rel=next]), the last page has no a[rel=next]. Photo, Instagram link.

enum AuthorPage {
    static let marloKeys = ["10556", "10624", "10559"].map(ArticleKey.init(rawValue:))
    static let marloPage2Keys = ["8534", "8466", "8454"].map(ArticleKey.init(rawValue:))

    static func marloPage1() throws -> Data { try ArticlePage.fixture("author-marlo-kerleroux.html") }
    static func marloPage2() throws -> Data { try ArticlePage.fixture("author-marlo-kerleroux-page-2.html") }

    static let defaultHead = """
        <div class="author-head"><span class="avatar avatar-initials" aria-hidden="true">CM</span>\
        <div><h1 class="page-title">Chloé Magron</h1><p class="page-sub">12 articles</p></div></div>
        """

    /// One article card of a list page, as the site writes it; a nil part is left out of the markup.
    static func card(
        _ path: String, _ title: String, heading: String = "h2", category: String? = "Actu",
        author: String? = "Chloé Magron", authorPath: String? = "/author/chloe-magron/", time: String? = "2026-11-25T09:00:00.000Z",
        image: String? = "/media/a.jpg", sponsored: Bool = false
    ) -> String {
        let picture = image.map { "<a class=\"card-media\" href=\"\(path)\"><img class=\"thumb\" src=\"\($0)\" alt=\"\"></a>" }
        let cat = category.map { "<a class=\"cat\" href=\"/category/actu/\">\($0)</a>" }
        let by = author.map { name in
            authorPath.map { "<a href=\"\($0)\">\(name)</a>" } ?? name
        }
        let date = time.map { "<time datetime=\"\($0)\">25 novembre 2026</time>" }
        let mark = sponsored ? "<span class=\"sponsored-tag\">Collaboration commerciale</span>" : nil
        let meta = [by, date, mark].compactMap { $0 }.joined(separator: " · ")
        return """
            <article class="card card-row">\(picture ?? "")<div class="card-body">\(cat ?? "")\
            <\(heading)><a href="\(path)">\(title)</a></\(heading)>\
            <p class="meta">\(meta)</p><p class="excerpt">Un extrait.</p></div></article>
            """
    }

    /// An author list page on the site's template around the given head, cards and pagination.
    static func page(head: String? = defaultHead, cards: [String] = [], pagination: String = "") -> Data {
        Data("""
            <!doctype html><html lang="fr"><head><title>Esprit Festivalier</title></head><body>
            <main id="contenu"><div class="wrap section listing"><div>\(head ?? "")\(cards.joined())\
            <nav class="pagination" aria-label="Pages">\(pagination)</nav></div>\
            <aside class="side"><h2>À la une</h2><div class="side-item"><a href="/hors-liste-99002/">Hors liste</a></div>\
            </aside></div></main></body></html>
            """.utf8)
    }

    static let next = "<a href=\"/author/chloe-magron/page/2/\" rel=\"next\">Suivant ›</a>"
}

/// Records every address asked for, answers with `answer`.
actor AddressLog {
    private(set) var urls: [URL] = []
    func record(_ url: URL) { urls.append(url) }
}

/// A source reading `data` as the page at the address asked for; the log tells which one that was.
func authorSource(
    serving data: Data, status: Int = 200, template: SiteTemplate = .v1, log: AddressLog = AddressLog()
) -> SitePageAuthorSource {
    SitePageAuthorSource(template: template, load: { url in
        await log.record(url)
        return served(data, at: url, status: status)
    })
}

func authorProfile(
    _ data: Data, slug: String = "chloe-magron", page: Int = 1, template: SiteTemplate = .v1
) async throws -> AuthorProfile {
    try await authorSource(serving: data, template: template).author(slug: slug, page: page)
}

// MARK: - Model fakes

let manoRef = AuthorRef(
    slug: "mano-le-bris", name: "Mano Le Bris", avatarURL: URL(string: "https://esprit-festivalier.fr/_avatar/m.jpg"),
    bio: "Reporter bénévole pour Esprit Festivalier")

func articleSummary(_ number: Int) -> ArticleSummary {
    ArticleSummary(
        key: ArticleKey(rawValue: "\(number)"), url: URL(string: "https://esprit-festivalier.fr/a-\(number)/")!,
        title: "Article \(number)")
}

func pageOf(
    _ numbers: [Int], more: Bool, name: String = "Mano Le Bris", bio: String? = nil, count: Int? = 5,
    links: [URL] = []
) -> AuthorProfile {
    AuthorProfile(
        slug: "mano-le-bris", name: name, avatarURL: nil, bio: bio, links: links, articleCount: count,
        articles: numbers.map(articleSummary), hasMore: more)
}

let noNetwork = URLError(.notConnectedToInternet)

/// Answers by page number, in order per page (the last answer of a page repeats); records the requests.
actor PagedAuthorSource: AuthorSource {
    var answers: [Int: [Result<AuthorProfile, any Error>]]
    private(set) var requested: [(slug: String, page: Int)] = []

    init(_ answers: [Int: [Result<AuthorProfile, any Error>]]) { self.answers = answers }

    func author(slug: String, page: Int) async throws -> AuthorProfile {
        requested.append((slug, page))
        var queue = answers[page] ?? [.failure(URLError(.fileDoesNotExist))]
        let answer = queue.count > 1 ? queue.removeFirst() : queue[0]
        answers[page] = queue
        return try answer.get()
    }

    var pages: [Int] { requested.map(\.page) }
}

/// Holds each request until the test answers it. A request nobody answers within 60 s fails with a timeout
/// (a slow CI runner needs the room), so a model that behaves differently from the spec fails its test
/// instead of hanging the run. A held request whose task is cancelled throws `URLError(.cancelled)`, as
/// URLSession does: a model that only looks for `CancellationError` takes it for a failure.
actor GatedAuthorSource: AuthorSource {
    private var pending: [(id: Int, continuation: CheckedContinuation<AuthorProfile, any Error>)] = []
    private var counter = 0
    private(set) var pages: [Int] = []

    func author(slug: String, page: Int) async throws -> AuthorProfile {
        pages.append(page)
        counter += 1
        let id = counter
        Task { [self] in
            try? await Task.sleep(for: .seconds(60))
            expire(id, with: URLError(.timedOut))
        }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { pending.append((id, $0)) }
        } onCancel: {
            Task { await self.expireAll(with: URLError(.cancelled)) }
        }
    }

    func answer(_ result: Result<AuthorProfile, any Error>) {
        guard !pending.isEmpty else { return }
        pending.removeFirst().continuation.resume(with: result)
    }

    private func expire(_ id: Int, with error: any Error) {
        guard let index = pending.firstIndex(where: { $0.id == id }) else { return }
        pending.remove(at: index).continuation.resume(throwing: error)
    }

    private func expireAll(with error: any Error) {
        let all = pending
        pending = []
        all.forEach { $0.continuation.resume(throwing: error) }
    }

    var waiting: Int { pending.count }

    /// Waits (at most 30 s) until a request is held; false when none came.
    func requestHeld() async -> Bool {
        for _ in 0..<3000 where pending.isEmpty { try? await Task.sleep(for: .milliseconds(10)) }
        return !pending.isEmpty
    }

    /// Gives a model that wrongly asks again the time to do it, then says which pages were asked.
    func pagesAfterSettling() async -> [Int] {
        try? await Task.sleep(for: .milliseconds(100))
        return pages
    }
}
