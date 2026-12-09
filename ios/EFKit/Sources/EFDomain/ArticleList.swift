import Foundation

/// A list page of the site that holds article cards (FR-032, ADR-007): a festival, an artist, a tag or a category.
public enum ArticleListRef: Hashable, Sendable {
    case festival(slug: String), artist(slug: String), tag(slug: String), category(slug: String)

    /// The list pages only; any other link is nil.
    public init?(link: SiteLink) {
        switch link {
        case .festival(let slug): self = .festival(slug: slug)
        case .artist(let slug): self = .artist(slug: slug)
        case .tag(let slug): self = .tag(slug: slug)
        case .category(let slug): self = .category(slug: slug)
        default: return nil
        }
    }

    /// The page on the site, from 1. A tag and a category have `/page/<n>/` from 2; a festival and an artist are
    /// one page. nil for a page below 1 or a slug the site never writes (anything but a-z, 0-9 and "-").
    public func address(page: Int) -> URL? {
        let (folder, slug) = switch self {
        case .festival(let value): ("festival", value)
        case .artist(let value): ("artiste", value)
        case .tag(let value): ("tag", value)
        case .category(let value): ("category", value)
        }
        let paged = switch self {
        case .tag, .category: true
        case .festival, .artist: false
        }
        guard page >= 1, paged || page == 1, !slug.isEmpty,
              slug.utf8.allSatisfy({ ($0 >= 97 && $0 <= 122) || ($0 >= 48 && $0 <= 57) || $0 == 45 })
        else { return nil }
        return URL(string: "https://\(SiteLink.siteHost)/\(folder)/\(slug)/" + (page > 1 ? "page/\(page)/" : ""))
    }
}

/// One page of a list page's articles.
public struct ArticleList: Sendable, Hashable {
    public let title: String
    public let articles: [ArticleSummary]
    public let hasMore: Bool

    public init(title: String, articles: [ArticleSummary], hasMore: Bool) {
        self.title = title
        self.articles = articles
        self.hasMore = hasMore
    }
}

public protocol ArticleListSource: Sendable {
    /// One page of a list page's articles; pages count from 1.
    func list(_ ref: ArticleListRef, page: Int) async throws -> ArticleList
}

extension Festival {
    /// The slug of the festival's page on the site; nil without one.
    public var siteSlug: String? {
        guard let pageURL, case .festival(let slug) = SiteLink(url: pageURL) else { return nil }
        return slug
    }
}
