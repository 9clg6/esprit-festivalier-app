import EFDomain
import Foundation

/// An artist's photo read from the site's page `/artiste/<slug>/`: the square (`r=1x1`) variant of the
/// JSON-LD `MusicGroup.image` and the `p.artist-credit` link. No image or no credit is no photo (a photo is
/// never shown without its credit); an image outside the site or a credit link outside Commons is refused.
/// A 404 is "no photo"; any other failure is thrown. Same loader as `SitePageAuthorSource`.
public struct SitePageArtistPhotoSource: ArtistPhotoSource {
    private let load: @Sendable (URL) async throws -> (Data, URLResponse)

    public init(
        load: @escaping @Sendable (URL) async throws -> (Data, URLResponse) = SitePageArticleContentSource.loadFromSite
    ) {
        self.load = load
    }

    public func photo(for artistId: Artist.ID) async throws -> ArtistPhoto? {
        let isSlug = artistId.utf8.allSatisfy { ($0 >= 97 && $0 <= 122) || ($0 >= 48 && $0 <= 57) || $0 == 45 }
        guard !artistId.isEmpty, isSlug,
              let url = URL(string: "https://\(SiteLink.siteHost)/artiste/\(artistId)/")
        else { return nil }
        let data: Data
        do {
            data = try await SitePageArticleContentSource.fetch(url, with: load)
        } catch ArticleContentError.httpStatus(404) {
            return nil
        }
        return Self.read(data, at: url)
    }

    private static func read(_ data: Data, at url: URL) -> ArtistPhoto? {
        let page = PageContext(document: HTMLDocument(data), base: url)
        let document = page.document
        guard let image = squareImage(in: document),
              let paragraph = document.first(where: { $0.name == "p" && $0.hasClass("artist-credit") }),
              let anchor = document.first(in: paragraph, where: { $0.name == "a" }),
              let creditURL = page.link(document[anchor].attribute("href")),
              creditURL.scheme == "https", creditURL.host() == "commons.wikimedia.org",
              creditURL.user() == nil, creditURL.port == nil
        else { return nil }
        let credit = document.text(of: anchor)
        return credit.isEmpty ? nil : ArtistPhoto(imageURL: image, credit: credit, creditURL: creditURL)
    }

    private static func isSquare(_ url: URL) -> Bool {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return items.contains { $0.name == "r" && $0.value == "1x1" }
    }

    /// The `r=1x1` image of the `MusicGroup` JSON-LD, when it is the site's.
    private static func squareImage(in document: HTMLDocument) -> URL? {
        let scripts = document.all(in: 0) { $0.name == "script" && $0.attribute("type") == "application/ld+json" }
        for script in scripts {
            let raw = document.text(of: script)
            guard let json = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any],
                  json["@type"] as? String == "MusicGroup"
            else { continue }
            let images = (json["image"] as? [String]) ?? (json["image"] as? String).map { [$0] } ?? []
            return images.lazy.compactMap { URL(string: $0) }.filter(isSquare).compactMap(PageContext.siteImage).first
        }
        return nil
    }
}
