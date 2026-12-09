import Foundation

public protocol FestivalSource: Sendable {
    func festivals(updatedSince: Date?) async throws -> [Festival]
    func festival(id: Festival.ID) async throws -> FestivalDetail
}

public protocol LineupSource: Sendable {
    func lineups() async throws -> [Lineup]
}

public protocol ArticleSource: Sendable {
    func articles(category: Article.Category?) async throws -> [Article]
}

public protocol ArtistSource: Sendable {
    func artists(ids: [Artist.ID]) async throws -> [Artist]
}

public protocol ArtistPhotoSource: Sendable {
    /// The artist's photo with its credit; nil when there is none.
    func photo(for artistId: Artist.ID) async throws -> ArtistPhoto?
}

public enum SourceError: Error, Equatable {
    case festivalNotFound(Festival.ID)
    case malformedFeed
    case authorNotFound(String)
}

public protocol AuthorSource: Sendable {
    /// One page of an author's articles; pages count from 1.
    func author(slug: String, page: Int) async throws -> AuthorProfile
}
