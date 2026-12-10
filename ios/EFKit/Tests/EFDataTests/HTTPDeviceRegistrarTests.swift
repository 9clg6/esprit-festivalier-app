import Foundation
import Testing
import EFData

// STORY-009 (push): the app sends its APNs device token to the Worker `POST /v1/devices`
// (body `{"token":"<lowercase hex>","platform":"ios"}`, 204 on success, 400 on invalid).
// Assumed API (EFData):
//   struct HTTPDeviceRegistrar: Sendable {
//     init(endpoint: URL, post: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse))
//     static func hex(_ token: Data) -> String   // lowercase, 2 chars per byte
//     func register(_ token: Data) async throws
//   }
// `endpoint` is the API base URL; the registrar POSTs to `<endpoint>/v1/devices`.
// - 2xx: returns; 400, 500 and transport errors: throw (the app retries on next launch);
// - no identifying header (Authorization, cookie) is added.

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

private func registrar(_ network: FakeNetwork) -> HTTPDeviceRegistrar {
    HTTPDeviceRegistrar(endpoint: base) { try await network.post($0) }
}

private let token = Data([0x00, 0x0f, 0xab, 0xff])

@Suite struct HTTPDeviceRegistrarTests {
    @Test func hexIsLowercaseWithTwoCharactersPerByte() {
        #expect(HTTPDeviceRegistrar.hex(token) == "000fabff")
    }

    @Test func aThirtyTwoByteTokenGivesSixtyFourCharacters() {
        let hex = HTTPDeviceRegistrar.hex(Data((0..<32).map { UInt8($0 * 8 + 7) }))

        #expect(hex.count == 64)
        #expect(hex == hex.lowercased())
        #expect(hex.allSatisfy { $0.isHexDigit })
    }

    @Test func theTokenIsPostedAsJSONToTheDevicesRoute() async throws {
        let network = FakeNetwork()

        try await registrar(network).register(token)

        let request = try #require(network.requests.first)
        #expect(network.requests.count == 1)
        #expect(request.httpMethod == "POST")
        #expect(request.url == URL(string: "https://api.example/v1/devices"))
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let body = try JSONDecoder().decode([String: String].self, from: #require(request.httpBody))
        #expect(body == ["token": "000fabff", "platform": "ios"])
    }

    @Test(arguments: [200, 201, 204])
    func aSuccessReturnsNormally(status: Int) async throws {
        let network = FakeNetwork()
        network.status = status

        try await registrar(network).register(token)
    }

    @Test(arguments: [400, 500])
    func aRefusalMakesRegisterThrow(status: Int) async {
        let network = FakeNetwork()
        network.status = status

        await #expect(throws: (any Error).self) { try await registrar(network).register(token) }
    }

    @Test func aTransportErrorMakesRegisterThrow() async {
        let network = FakeNetwork()
        network.failure = FakeNetwork.Offline()

        await #expect(throws: (any Error).self) { try await registrar(network).register(token) }
    }

    @Test func noIdentifyingHeaderIsAdded() async throws {
        let network = FakeNetwork()

        try await registrar(network).register(token)

        let headers = Set(try #require(network.requests.first).allHTTPHeaderFields?.keys.map { $0.lowercased() } ?? [])
        #expect(headers.isDisjoint(with: ["authorization", "cookie"]))
        #expect(headers.subtracting(["content-type", "accept", "user-agent", "content-length"]).isEmpty)
    }
}
