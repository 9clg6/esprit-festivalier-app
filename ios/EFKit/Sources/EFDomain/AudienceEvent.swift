import Foundation

/// One anonymous audience event (STORY-030, FR-026, NFR-005): what happened and on which Paris day,
/// never who or when. A festival event carries `festivalId`, an article read `articleId` (ADR-007).
public struct AudienceEvent: Sendable, Codable, Hashable {
    /// The raw values are the names `POST /v1/events` takes.
    public enum Kind: String, Sendable, Codable, CaseIterable {
        case festivalView = "festival_view"
        case favoriteAdd = "favorite_add"
        case ticketClick = "ticket_click"
        case discountUse = "discount_use"
        case articleView = "article_view"
    }

    public let type: Kind
    public let festivalId: Festival.ID?
    public let articleId: ArticleKey?
    /// "yyyy-MM-dd", Paris day.
    public let day: String

    public static func festival(_ kind: Kind, _ id: Festival.ID, day: String) -> AudienceEvent {
        AudienceEvent(type: kind, festivalId: id, articleId: nil, day: day)
    }

    public static func article(_ key: ArticleKey, day: String) -> AudienceEvent {
        AudienceEvent(type: .articleView, festivalId: nil, articleId: key, day: day)
    }

    /// `{"events":[...]}`.
    public static func encodeBatch(_ events: [AudienceEvent]) throws -> Data {
        try JSONEncoder().encode(["events": events])
    }
}

/// Where a batch goes: the Worker (STORY-009). Throws when the batch did not arrive.
public protocol AudienceSender: Sendable {
    func send(_ events: [AudienceEvent]) async throws
}
