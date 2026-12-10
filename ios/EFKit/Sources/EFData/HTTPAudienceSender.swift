import Foundation
import EFDomain

/// Sends the audience events to the Worker's `POST /v1/events` (STORY-009), 500 at a time.
/// A 400 means the batch is malformed: it is dropped, retrying it could never succeed.
public struct HTTPAudienceSender: AudienceSender {
    public static let batchLimit = 500

    struct Rejected: Error { let status: Int }

    private let endpoint: URL
    private let post: @Sendable (URLRequest) async throws -> (Data, URLResponse)

    public init(endpoint: URL, post: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse)) {
        self.endpoint = endpoint
        self.post = post
    }

    // ponytail: chunks are not acknowledged one by one, so if a later chunk fails the earlier ones are
    // resent on the next flush (double count, only with more than 500 pending). Upgrade path:
    // acknowledge per chunk in AudienceMeter.flush.
    public func send(_ events: [AudienceEvent]) async throws {
        for start in stride(from: 0, to: events.count, by: Self.batchLimit) {
            let chunk = Array(events[start..<min(start + Self.batchLimit, events.count)])
            var request = URLRequest(url: endpoint.appending(path: "v1/events"))
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try AudienceEvent.encodeBatch(chunk)
            let (_, response) = try await post(request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(status) || status == 400 else { throw Rejected(status: status) }
        }
    }
}
