import Foundation

/// Sends the APNs device token to the Worker's `POST /v1/devices` (STORY-009).
/// A refusal or a network error throws: the app tries again at the next launch.
public struct HTTPDeviceRegistrar: Sendable {
    struct Rejected: Error { let status: Int }

    private let endpoint: URL
    private let post: @Sendable (URLRequest) async throws -> (Data, URLResponse)

    public init(endpoint: URL, post: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse)) {
        self.endpoint = endpoint
        self.post = post
    }

    public static func hex(_ token: Data) -> String {
        token.map { String(format: "%02x", $0) }.joined()
    }

    public func register(_ token: Data) async throws {
        var request = URLRequest(url: endpoint.appending(path: "v1/devices"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["token": Self.hex(token), "platform": "ios"])
        let (_, response) = try await post(request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw Rejected(status: status) }
    }
}
