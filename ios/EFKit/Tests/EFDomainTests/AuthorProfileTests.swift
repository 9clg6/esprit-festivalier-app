import Foundation
import Testing
import EFDomain

// STORY-057 (ADR-007 "2. Auteurs"): the profile the screen shows, and the port that gives it.
// Assumed API (EFDomain): AuthorProfile(slug:name:avatarURL:bio:links:articleCount:articles:hasMore:),
// Sendable, Codable, Hashable; protocol AuthorSource: Sendable.

@Suite struct AuthorProfileTests {
    private let profile = AuthorProfile(
        slug: "mano-le-bris", name: "Mano Le Bris", avatarURL: URL(string: "https://esprit-festivalier.fr/_avatar/a.jpg"),
        bio: "Reporter bénévole pour Esprit Festivalier", links: [URL(string: "https://www.instagram.com/manoverso")!],
        articleCount: 1,
        articles: [ArticleSummary(
            key: ArticleKey(rawValue: "10675"), url: URL(string: "https://esprit-festivalier.fr/x-10675/")!, title: "X")],
        hasMore: false)

    @Test func aProfileSurvivesEncodingAndDecoding() throws {
        let decoded = try JSONDecoder().decode(AuthorProfile.self, from: JSONEncoder().encode(profile))

        #expect(decoded == profile)
    }

    @Test func twoProfilesDifferingByOneFieldAreDifferent() {
        let more = AuthorProfile(
            slug: profile.slug, name: profile.name, avatarURL: profile.avatarURL, bio: profile.bio,
            links: profile.links, articleCount: profile.articleCount, articles: profile.articles, hasMore: true)

        #expect(more != profile)
        #expect(Set([profile, more]).count == 2)
    }

    @Test func aSourceCanBeUsedWithoutKnowingItsKind() async throws {
        struct Fixed: AuthorSource {
            let profile: AuthorProfile
            func author(slug: String, page: Int) async throws -> AuthorProfile { profile }
        }
        let source: any AuthorSource = Fixed(profile: profile)

        #expect(try await source.author(slug: "mano-le-bris", page: 1) == profile)
    }
}
