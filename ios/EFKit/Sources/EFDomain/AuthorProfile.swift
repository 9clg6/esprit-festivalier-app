import Foundation

/// An author's page (FR-029): the head and one page of articles.
public struct AuthorProfile: Sendable, Codable, Hashable {
    public let slug: String
    public let name: String
    /// nil: the screen shows the initials.
    public let avatarURL: URL?
    public let bio: String?
    /// External links of the head.
    public let links: [URL]
    public let articleCount: Int?
    public let articles: [ArticleSummary]
    public let hasMore: Bool

    public init(
        slug: String, name: String, avatarURL: URL?, bio: String?, links: [URL], articleCount: Int?,
        articles: [ArticleSummary], hasMore: Bool
    ) {
        self.slug = slug
        self.name = name
        self.avatarURL = avatarURL
        self.bio = bio
        self.links = links
        self.articleCount = articleCount
        self.articles = articles
        self.hasMore = hasMore
    }
}
