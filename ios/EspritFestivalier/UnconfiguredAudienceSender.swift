import EFDomain

/// The Worker's `POST /v1/events` (STORY-009) is not there yet: sending fails, so the events stay queued
/// (a sender that "succeeds" would drop them). Replaced by the real client with STORY-009.
struct UnconfiguredAudienceSender: AudienceSender {
    struct NotConfigured: Error {}

    func send(_ events: [AudienceEvent]) async throws { throw NotConfigured() }
}
