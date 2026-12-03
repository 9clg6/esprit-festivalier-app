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
        guard let url = SiteLink.authorAddress(slug: slug, page: page) else { throw SourceError.authorNotFound(slug) }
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
        var links: [URL] = []
        for anchor in document.all(in: head, where: { $0.name == "a" }) {
            if let link = page.link(document[anchor].attribute("href")), Self.isExternal(link), !links.contains(link) {
                links.append(link)
            }
        }
        let hasMore = document.first(in: main) {
            $0.name == "a" && ($0.attribute("rel")?.split(separator: " ").contains("next") ?? false)
        } != nil
        return AuthorProfile(
            slug: slug, name: name,
            avatarURL: avatar.flatMap { page.link(document[$0].attribute("src")).flatMap(PageContext.siteImage) },
            bio: nil, links: links, articleCount: count, articles: page.articleCards(in: main, template: template),
            hasMore: hasMore)
    }

    /// Another site, with a host and no credentials.
    private static func isExternal(_ url: URL) -> Bool {
        guard case .external = SiteLink(url: url) else { return false }
        return url.host()?.isEmpty == false && url.user() == nil && url.password() == nil
    }
}
