import Foundation
import Testing
import EFDomain
import EFData

// STORY-057 review: a link to /author/<slug>/ whose slug the app cannot ask the site for (outside a-z, 0-9
// and hyphen: `jean_dupont`, `Jean-Dupont`, `%C3%A9lodie`) is not routed to the author screen, where it
// could only fail with a retry that never works: it opens the site, as before the author screen existed.
// A readable slug still opens the author screen (ArticleReaderModelTests).

private let article = Article(
    id: "10675", title: "Titre", link: URL(string: "https://esprit-festivalier.fr/titre-10675/")!,
    category: .actu, author: "Mano Le Bris", publishedAt: Date(timeIntervalSince1970: 1_794_000_000),
    imageURL: nil, excerpt: "Extrait.")

@MainActor @Suite struct AuthorLinkDestinationTests {
    @Test(arguments: [
        "https://esprit-festivalier.fr/author/jean_dupont/", "https://esprit-festivalier.fr/author/Jean-Dupont/",
        "https://esprit-festivalier.fr/author/%C3%A9lodie/", "http://www.esprit-festivalier.fr/author/jean.dupont/"
    ])
    func anAuthorLinkTheAppCannotReadOpensTheSiteNotTheAuthorScreen(address: String) throws {
        let model = ArticleReaderModel(article: article, source: MockArticleContentSource())
        let url = try #require(URL(string: address))

        let destination = model.destination(for: url)

        guard case let .external(opened) = destination else {
            Issue.record("\(address) opens \(destination), not the site")
            return
        }
        #expect(opened.path(percentEncoded: false).hasPrefix("/author/"))
        #expect(opened.host() == "esprit-festivalier.fr")
    }

    @Test(arguments: ["jean-dupont", "mano-le-bris"])
    func aReadableAuthorLinkStillOpensTheAuthorScreen(slug: String) throws {
        let model = ArticleReaderModel(article: article, source: MockArticleContentSource())
        let url = try #require(URL(string: "https://esprit-festivalier.fr/author/\(slug)/"))

        #expect(model.destination(for: url) == .author(slug: slug))
    }
}
