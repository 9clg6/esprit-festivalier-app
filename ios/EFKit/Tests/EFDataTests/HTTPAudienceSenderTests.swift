import Foundation
import Testing
import EFDomain
import EFData

// STORY-009 / STORY-030: the app sends anonymous audience events to the Worker `POST /v1/events`
// (body `{"events":[...]}`, 1..500 events, 204 on success, 400 on invalid).
// Assumed API (EFData):
//   struct HTTPAudienceSender: AudienceSender {
//     static let batchLimit = 500
//     init(endpoint: URL, post: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse))
//   }
// `endpoint` is the API base URL; the sender POSTs to `<endpoint>/v1/events`.
// - empty array: no request; more than 500: split in order into requests of at most 500;
// - 2xx: returns; 400: returns (a malformed batch never succeeds, it is dropped, not retried forever);
// - other statuses and transport errors: throws (the queue keeps the events);
// - no identifying header is added.

/// A fake network: records every request, answers with `status` or throws `failure`.
private final class FakeNetwork: @unchecked Sendable {
    struct Offline: Error {}
    private let lock = NSLock()
    private var recorded: [URLRequest] = []
    var status = 204
    var failure: Error?

    var requests: [URLRequest] { lock.withLock { recorded } }

    func post(_ request: URLRequest) async throws -> (Data, URLResponse) {
        lock.withLock { recorded.append(request) }
        if let failure { throw failure }
        let url = request.url ?? URL(string: "https://invalid")!
        return (Data(), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}

private let base = URL(string: "https://api.example")!

private func sender(_ network: FakeNetwork) -> HTTPAudienceSender {
    HTTPAudienceSender(endpoint: base) { try await network.post($0) }
}

private func events(_ count: Int) -> [AudienceEvent] {
    (0..<count).map { .festival(.festivalView, "festival-\($0)", day: "2026-06-19") }
}

private func sentEvents(_ request: URLRequest) throws -> [AudienceEvent] {
    try JSONDecoder().decode([String: [AudienceEvent]].self, from: request.httpBody ?? Data())["events"] ?? []
}

@Suite struct HTTPAudienceSenderTests {
    @Test func aBatchIsPostedAsJSONToTheEventsRoute() async throws {
        let network = FakeNetwork()
        let batch: [AudienceEvent] = [.festival(.ticketClick, "hellfest-2026", day: "2026-06-20"), .article(ArticleKey(rawValue: "10675"), day: "2026-06-20")]

        try await sender(network).send(batch)

        let request = try #require(network.requests.first)
        #expect(network.requests.count == 1)
        #expect(request.httpMethod == "POST")
        #expect(request.url == URL(string: "https://api.example/v1/events"))
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(try sentEvents(request) == batch)
        let expected = try JSONDecoder().decode([String: [AudienceEvent]].self, from: AudienceEvent.encodeBatch(batch))
        #expect(try JSONDecoder().decode([String: [AudienceEvent]].self, from: #require(request.httpBody)) == expected)
    }

    @Test func noEventsMeansNoRequest() async throws {
        let network = FakeNetwork()

        try await sender(network).send([])

        #expect(network.requests.isEmpty)
    }

    @Test func theBatchLimitIsWhatTheWorkerAccepts() {
        #expect(HTTPAudienceSender.batchLimit == 500)
    }

    @Test func exactlyTheLimitGoesInOneRequest() async throws {
        let network = FakeNetwork()

        try await sender(network).send(events(500))

        #expect(network.requests.count == 1)
    }

    @Test func moreThanTheLimitIsSplitInOrder() async throws {
        let network = FakeNetwork()
        let all = events(1201)

        try await sender(network).send(all)

        let chunks = try network.requests.map(sentEvents)
        #expect(chunks.map(\.count) == [500, 500, 201])
        #expect(chunks.flatMap { $0 } == all)
    }

    @Test(arguments: [200, 201, 204])
    func aSuccessReturnsNormally(status: Int) async throws {
        let network = FakeNetwork()
        network.status = status

        try await sender(network).send(events(1))
    }

    @Test func aRejectedBatchIsDroppedNotRetriedForever() async throws {
        let network = FakeNetwork()
        network.status = 400

        try await sender(network).send(events(1))

        #expect(network.requests.count == 1)
    }

    @Test(arguments: [429, 500, 503])
    func otherStatusesMakeSendThrow(status: Int) async {
        let network = FakeNetwork()
        network.status = status

        await #expect(throws: (any Error).self) { try await sender(network).send(events(1)) }
    }

    @Test func aTransportErrorMakesSendThrow() async {
        let network = FakeNetwork()
        network.failure = FakeNetwork.Offline()

        await #expect(throws: (any Error).self) { try await sender(network).send(events(1)) }
    }

    @Test func noIdentifyingHeaderIsAdded() async throws {
        let network = FakeNetwork()

        try await sender(network).send(events(1))

        let headers = Set(try #require(network.requests.first).allHTTPHeaderFields?.keys.map { $0.lowercased() } ?? [])
        #expect(headers.isDisjoint(with: ["authorization", "cookie", "x-device-id", "x-user-id"]))
        #expect(headers.subtracting(["content-type", "accept", "user-agent", "content-length"]).isEmpty)
    }
}
