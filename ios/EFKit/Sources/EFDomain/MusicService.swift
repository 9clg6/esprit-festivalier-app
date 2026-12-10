import Foundation

/// STORY-101: where to listen to an artist. A search URL on the name (universal link, no API, no key).
public enum MusicService: CaseIterable, Sendable {
    case appleMusic, spotify, deezer

    public var title: String {
        switch self {
        case .appleMusic: "Apple Music"
        case .spotify: "Spotify"
        case .deezer: "Deezer"
        }
    }

    /// The name is encoded strictly (unreserved characters only): « & », « + » and « / » stay inside the query.
    public func searchURL(for artist: String) -> URL {
        let unreserved = CharacterSet(
            charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        let name = artist.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
        switch self {
        case .appleMusic: return URL(string: "https://music.apple.com/fr/search?term=\(name)")!
        case .spotify: return URL(string: "https://open.spotify.com/search/\(name)")!
        case .deezer: return URL(string: "https://www.deezer.com/fr/search/\(name)")!
        }
    }
}
