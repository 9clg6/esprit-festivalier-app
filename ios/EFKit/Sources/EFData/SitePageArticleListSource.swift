import EFDomain
import Foundation

/// A list page of the site (ADR-007): the title of `main#contenu`'s first `h1.page-title`, and its `article.card`s.
/// Same fetch and errors as `SitePageAuthorSource`; a page without main or title, or whose articles are no cards,
/// is `unreadable` (a changed template must show, not an empty list).
public struct SitePageArticleListSource: ArticleListSource {
    private let template: SiteTemplate
    private let load: @Sendable (URL) async throws -> (Data, URLResponse)

    public init(
        template: SiteTemplate = .v1,
        load: @escaping @Sendable (URL) async throws -> (Data, URLResponse) = SitePageArticleContentSource.loadFromSite
    ) {
        self.template = template
        self.load = load
    }

    public func list(_ ref: ArticleListRef, page: Int) async throws -> ArticleList {
        guard let url = ref.address(page: page) else { throw SourceError.malformedFeed }
        let data = try await SitePageArticleContentSource.fetch(url, with: load)
        return try await Self.read(data, at: url, template: template)
    }

    /// Off the caller's actor: the reader runs on every page.
    private static func read(_ data: Data, at url: URL, template: SiteTemplate) async throws -> ArticleList {
        let page = PageContext(document: HTMLDocument(data), base: url)
        let document = page.document
        guard let main = document.first(where: { $0.attribute("id") == template.mainID }),
              let heading = document.first(in: main, where: { $0.name == "h1" && $0.hasClass(template.pageTitle) }),
              case let title = document.text(of: heading), !title.isEmpty
        else { throw ArticleContentError.unreadable }
        let articles = page.articleCards(in: main, template: template)
        // Articles that are no cards: the template changed.
        if articles.isEmpty, document.first(in: main, where: { $0.name == "article" }) != nil,
           document.first(in: main, where: { $0.name == "article" && $0.hasClass(template.card) }) == nil {
            throw ArticleContentError.unreadable
        }
        let hasMore = document.first(in: main) {
            $0.name == "a" && ($0.attribute("rel")?.split(separator: " ").contains("next") ?? false)
        } != nil
        return ArticleList(title: title, articles: articles, hasMore: hasMore)
    }
}
