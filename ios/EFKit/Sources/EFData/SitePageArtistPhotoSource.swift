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
        try await profile(for: artistId)?.photo
    }

    /// The page's photo and bio in one fetch; nil when the site does not know the artist.
    public func profile(for artistId: Artist.ID) async throws -> ArtistProfile? {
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
        return ArtistProfile(photo: Self.readPhoto(data, at: url), bio: Self.readBio(data))
    }

    /// The JSON-LD `MusicGroup.description`: entities decoded, trimmed, paragraphs kept; empty is no bio.
    private static func readBio(_ data: Data) -> String? {
        let document = HTMLDocument(data)
        guard let group = musicGroup(in: document), let raw = group["description"] as? String else { return nil }
        let bio = HTMLEntity.decode(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        return bio.isEmpty ? nil : bio
    }

    private static func readPhoto(_ data: Data, at url: URL) -> ArtistPhoto? {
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
        guard let json = musicGroup(in: document) else { return nil }
        let images = (json["image"] as? [String]) ?? (json["image"] as? String).map { [$0] } ?? []
        return images.lazy.compactMap { URL(string: $0) }.filter(isSquare).compactMap(PageContext.siteImage).first
    }

    private static func musicGroup(in document: HTMLDocument) -> [String: Any]? {
        let scripts = document.all(in: 0) { $0.name == "script" && $0.attribute("type") == "application/ld+json" }
        return scripts.lazy.compactMap { script in
            (try? JSONSerialization.jsonObject(with: Data(document.text(of: script).utf8))) as? [String: Any]
        }.first { $0["@type"] as? String == "MusicGroup" }
    }
}
