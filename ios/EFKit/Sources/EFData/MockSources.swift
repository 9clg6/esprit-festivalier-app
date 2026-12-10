import EFDomain
import Foundation

public struct MockFestivalSource: FestivalSource {
    public init() {}

    // ponytail: the demo is static, so `updatedSince` is ignored.
    public func festivals(updatedSince: Date?) async throws -> [Festival] {
        MockCatalog.shared.festivals.map(\.festival)
    }

    public func festival(id: Festival.ID) async throws -> FestivalDetail {
        guard let detail = MockCatalog.shared.festivals.first(where: { $0.festival.id == id }) else {
            throw SourceError.festivalNotFound(id)
        }
        return detail
    }
}

public struct MockLineupSource: LineupSource {
    public init() {}

    public func lineups() async throws -> [Lineup] {
        MockCatalog.shared.lineups
    }
}

public struct MockArticleSource: ArticleSource {
    public init() {}

    public func articles(category: Article.Category?) async throws -> [Article] {
        let all = MockCatalog.shared.articles
        guard let category else { return all }
        return all.filter { $0.category == category }
    }
}

public struct MockArtistSource: ArtistSource {
    public init() {}

    /// Unknown ids are ignored.
    public func artists(ids: [Artist.ID]) async throws -> [Artist] {
        let wanted = Set(ids)
        return MockCatalog.shared.artists.filter { wanted.contains($0.id) }
    }
}

/// The demo photos are the ones of the demo artists (`artists.json`), so both sources say the same thing.
public struct MockArtistPhotoSource: ArtistPhotoSource {
    public init() {}

    public func photo(for artistId: Artist.ID) async throws -> ArtistPhoto? {
        MockCatalog.shared.artists.first { $0.id == artistId }?.photo
    }
}

// ponytail: the bundled demo articles have no body yet; a demo line stands in until they do.
/// The demo articles' text without network: the listed article's body, or its excerpt.
public struct MockArticleContentSource: ArticleContentSource {
    public init() {}

    public func content(at url: URL) async throws -> ArticleContent {
        let key = ArticleKey(url: url)
        guard let article = MockCatalog.shared.articles.first(where: { ArticleKey(url: $0.link) == key }) else {
            throw ArticleContentError.unreadable
        }
        let paragraphs = article.body.isEmpty ? [article.excerpt] : article.body
        let text = paragraphs.filter { !$0.isEmpty }
        return ArticleContent(
            key: key, url: article.link, title: article.title, chapo: nil, category: article.category,
            author: nil, festival: Self.festival(of: key), publishedAt: article.publishedAt, modifiedAt: nil,
            readingMinutes: nil,
            cover: article.imageURL.map { ArticleImage(url: $0, width: nil, height: nil, alt: nil, caption: nil) },
            blocks: (text.isEmpty ? ["Texte de démonstration."] : text).map { .paragraph([InlineRun(text: $0)]) },
            tags: [], related: [], isSponsored: article.isSponsored, parserVersion: SiteTemplate.v1.parserVersion)
    }

    /// UI fixture: the Terres du Son 2027 article cites Hellfest, which has a demo lineup.
    private static func festival(of key: ArticleKey) -> FestivalRef? {
        key.rawValue == "10672" ? FestivalRef(slug: "hellfest", name: "Hellfest") : nil
    }
}

/// The demo articles by author, with the site's slugs (the name without accents, hyphenated).
public struct MockAuthorSource: AuthorSource {
    private let pageSize: Int

    public init(pageSize: Int = 10) { self.pageSize = pageSize }

    public func author(slug: String, page: Int) async throws -> AuthorProfile {
        let articles = MockCatalog.shared.articles.filter { Self.slug(of: $0.author) == slug }
        guard let first = articles.first else { throw SourceError.authorNotFound(slug) }
        let start = (max(page, 1) - 1) * pageSize
        let cards = articles.dropFirst(start).prefix(pageSize).map {
            ArticleSummary(
                key: ArticleKey(url: $0.link), url: $0.link, title: $0.title, category: $0.category,
                author: $0.author, publishedAt: $0.publishedAt, imageURL: $0.imageURL, authorSlug: slug)
        }
        return AuthorProfile(
            slug: slug, name: first.author, avatarURL: nil, bio: nil, links: [], articleCount: articles.count,
            articles: Array(cards), hasMore: start + pageSize < articles.count)
    }

    private static func slug(of name: String) -> String {
        name.folding(options: .diacriticInsensitive, locale: nil).lowercased().replacingOccurrences(of: " ", with: "-")
    }
}

/// The demo articles for any list page, in the demo JSON's order (smallest mock: previews and the UI test). A
/// section's list (`.category`) is its archive: « Archive <Section> 1 » … « Archive <Section> 5 », older than the demo.
public struct MockArticleListSource: ArticleListSource {
    private static let archiveSize = 5
    private let pageSize: Int

    public init(pageSize: Int = 10) { self.pageSize = pageSize }

    public func list(_ ref: ArticleListRef, page: Int) async throws -> ArticleList {
        let start = (max(page, 1) - 1) * pageSize
        if case .category(let slug) = ref, let category = Article.Category(siteSlug: slug) {
            let numbers = (1...Self.archiveSize).dropFirst(start).prefix(pageSize)
            return ArticleList(
                title: category.rawValue, articles: numbers.map { archive(category, slug: slug, $0) },
                hasMore: start + pageSize < Self.archiveSize)
        }
        let articles = MockCatalog.shared.articles
        let cards = articles.dropFirst(start).prefix(pageSize).map {
            ArticleSummary(
                key: ArticleKey(url: $0.link), url: $0.link, title: $0.title, category: $0.category,
                author: $0.author, publishedAt: $0.publishedAt, imageURL: $0.imageURL)
        }
        return ArticleList(title: "Articles", articles: Array(cards), hasMore: start + pageSize < articles.count)
    }

    /// Numbers from 900 001 up (the demo's stop at 10 678) and per section, so no key is the demo's or another list's.
    private func archive(_ category: Article.Category, slug: String, _ number: Int) -> ArticleSummary {
        let section = Article.Category.known.firstIndex(of: category) ?? 0
        let url = URL(string: "https://esprit-festivalier.fr/archive-\(slug)-\(900_001 + section * 100 + number)/")!
        return ArticleSummary(
            key: ArticleKey(url: url), url: url, title: "Archive \(category.rawValue) \(number)", category: category,
            author: "Mano", publishedAt: Date(timeIntervalSince1970: 1_700_000_000 - Double(number) * 86_400))
    }
}
