import EFDomain

/// The demo / unconfigured fallback (mock data, UI tests, missing `EF_API_URL`): sending fails, so the events
/// stay queued (a sender that "succeeds" would drop them) and never reach the server.
struct UnconfiguredAudienceSender: AudienceSender {
    struct NotConfigured: Error {}

    func send(_ events: [AudienceEvent]) async throws { throw NotConfigured() }
}
