import Foundation

/// An artist's photo: the site's square (`r=1x1`) copy of a Wikimedia Commons file, with the credit as the
/// site writes it. A photo never travels without its credit.
public struct ArtistPhoto: Sendable, Codable, Hashable {
    public let imageURL: URL
    /// « Photo : Anne Varak · CC BY 2.0 · Wikimedia Commons ».
    public let credit: String
    /// The Commons file page.
    public let creditURL: URL

    public init(imageURL: URL, credit: String, creditURL: URL) {
        self.imageURL = imageURL
        self.credit = credit
        self.creditURL = creditURL
    }

    /// The same square image at `width` pixels (`w`): avatars do not need the 1200 px one.
    public func resized(toWidth width: Int) -> URL {
        guard var components = URLComponents(url: imageURL, resolvingAgainstBaseURL: true) else { return imageURL }
        components.queryItems = (components.queryItems ?? []).filter { $0.name != "w" }
            + [URLQueryItem(name: "w", value: String(width))]
        return components.url ?? imageURL
    }
}

/// What the site's artist page says: the photo and the bio, each optional and independent of the other.
public struct ArtistProfile: Sendable, Codable, Hashable {
    public let photo: ArtistPhoto?
    public let bio: String?

    public init(photo: ArtistPhoto? = nil, bio: String? = nil) {
        self.photo = photo
        self.bio = bio
    }
}
