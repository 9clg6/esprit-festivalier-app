/// Every marker of the site's article page, in one place (ADR-007). A template change on the site =
/// a new version here and new fixtures, nothing elsewhere.
public struct SiteTemplate: Sendable {
    /// Carried by every `ArticleContent`: counts our readings of the page (a copy of another version is read
    /// again), not the site's templates; `v1` keeps its name.
    public var parserVersion: Int
    /// `id` of the only region read (`main#contenu`).
    public var mainID: String
    // Classes.
    public var title: String
    public var chapo: String
    public var category: String
    public var festival: String
    public var byline: String
    public var avatar: String
    public var cover: String
    public var body: String
    public var bodyEnd: String
    public var readAlso: String
    public var tags: String
    public var authorBox: String
    public var related: String
    public var card: String
    /// The line of a card holding its author link and its date.
    public var cardMeta: String
    public var thumb: String
    /// The head of an author page, and the line under its name that holds the article count.
    public var authorHead: String
    public var pageSub: String
    /// The title of a list page (`h1.page-title`).
    public var pageTitle: String
    /// Marks a sponsored card (`span.sponsored-tag`).
    public var sponsored: String
    /// Marks a sponsored article page (`p.sponsored-line`, after the byline).
    public var sponsoredLine: String
    /// Text after the number of minutes in the byline.
    public var readingTime: String
    /// A bold-only paragraph shorter than this is a level 3 heading.
    public var boldHeadingMaxLength: Int

    // swiftlint:disable:next identifier_name
    public static let v1 = SiteTemplate(
        parserVersion: 2, mainID: "contenu", title: "article-title", chapo: "article-chapo", category: "cat",
        festival: "festival-tag", byline: "byline", avatar: "avatar", cover: "article-cover", body: "article-body",
        bodyEnd: "read-end", readAlso: "read-also", tags: "tags", authorBox: "author-box", related: "related",
        card: "card", cardMeta: "meta", thumb: "thumb", authorHead: "author-head", pageSub: "page-sub",
        pageTitle: "page-title", sponsored: "sponsored-tag", sponsoredLine: "sponsored-line",
        readingTime: "min de lecture",
        boldHeadingMaxLength: 120
    )
}
