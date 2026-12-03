import EFDomain
import Foundation

/// An author's page read from the site (ADR-007 "2. Auteurs"): `div.author-head` and the cards of the list.
/// Same fetch and errors as `SitePageArticleContentSource`; a page without head or name is `unreadable`
/// (a changed template must show, not an empty author).
public struct SitePageAuthorSource: AuthorSource {
    private let template: SiteTemplate
    private let load: @Sendable (URL) async throws -> (Data, URLResponse)

    public init(
        template: SiteTemplate = .v1,
        load: @escaping @Sendable (URL) async throws -> (Data, URLResponse) = SitePageArticleContentSource.loadFromSite
    ) {
        self.template = template
        self.load = load
    }

    public func author(slug: String, page: Int) async throws -> AuthorProfile {
        // The slug goes into the path: only what the site writes in one, never a separator or an escape.
        guard page >= 1, !slug.isEmpty,
              slug.utf8.allSatisfy({ ($0 >= 97 && $0 <= 122) || ($0 >= 48 && $0 <= 57) || $0 == 45 }),
              let url = URL(string: "https://\(SiteLink.siteHost)/author/\(slug)/" + (page > 1 ? "page/\(page)/" : ""))
        else { throw SourceError.authorNotFound(slug) }
        let data = try await SitePageArticleContentSource.fetch(url, with: load)
        return try await Self.read(data, slug: slug, at: url, template: template)
    }

    /// Off the caller's actor: the reader runs on every page.
    private static func read(
        _ data: Data, slug: String, at url: URL, template: SiteTemplate
    ) async throws -> AuthorProfile {
        let page = PageContext(document: HTMLDocument(data), base: url)
        let document = page.document
        guard let main = document.first(where: { $0.attribute("id") == template.mainID }),
              let head = document.first(in: main, where: { $0.hasClass(template.authorHead) }),
              let name = document.first(in: head, where: { $0.name == "h1" }).map(document.text(of:)),
              !name.isEmpty
        else { throw ArticleContentError.unreadable }
        let avatar = document.first(in: head) { $0.name == "img" && $0.hasClass(template.avatar) }
        let count = document.first(in: head) { $0.hasClass(template.pageSub) }
            .flatMap { Int(document.text(of: $0).prefix(while: \.isNumber)) }
        let links = document.all(in: head) { $0.name == "a" }
            .compactMap { page.link(document[$0].attribute("href")) }
            .filter { ["http", "https"].contains($0.scheme?.lowercased()) }
        let hasMore = document.first(in: main) {
            $0.name == "a" && ($0.attribute("rel")?.split(separator: " ").contains("next") ?? false)
        } != nil
        return AuthorProfile(
            slug: slug, name: name,
            avatarURL: avatar.flatMap { page.link(document[$0].attribute("src")).flatMap(PageContext.siteImage) },
            bio: nil, links: links, articleCount: count, articles: page.articleCards(in: main, template: template),
            hasMore: hasMore)
    }
}
