import CryptoKit
import Foundation
import EFData

// STORY-007: an in-memory R2. It serves the files of Fixtures/snapshot/v1 (the real nightly snapshot,
// trimmed to 3 festivals: hellfest, francofolies, and festival-celte-en-gevaudan which has a season, no dates)
// with a manifest computed the way the pipeline does. No real network.

func sha256Hex(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

let noSnapshotNetwork: @Sendable (URL) async throws -> Data = { _ in throw URLError(.notConnectedToInternet) }

actor FakeSnapshotServer {
    nonisolated let baseURL = URL(string: "https://snapshot.test/")!
    /// Every path asked for, in order ("v1/manifest.json", "v1/festivals/hellfest.json"...).
    private(set) var requests: [String] = []
    private var files: [String: Data]
    private var wrongBytes: [String: Data] = [:]
    private var unreachable: Set<String> = []

    init(files: [String: Data]) {
        self.files = files
        self.files["v1/manifest.json"] = Self.manifest(of: files)
    }

    /// The trimmed real snapshot.
    static func fixture() throws -> FakeSnapshotServer {
        let root = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/snapshot")
        var files: [String: Data] = [:]
        let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey])
        for case let url as URL in walker ?? FileManager.DirectoryEnumerator() where url.pathExtension == "json" {
            files[String(url.path.dropFirst(root.path.count + 1))] = try Data(contentsOf: url)
        }
        return FakeSnapshotServer(files: files)
    }

    nonisolated var fetch: @Sendable (URL) async throws -> Data {
        { url in try await self.serve(url) }
    }

    private func serve(_ url: URL) throws -> Data {
        let path = String(url.path.dropFirst())
        requests.append(path)
        if unreachable.contains(path) { throw URLError(.networkConnectionLost) }
        guard let data = wrongBytes[path] ?? files[path] else { throw URLError(.fileDoesNotExist) }
        return data
    }

    var manifestFiles: [ManifestEntry] { Self.entries(of: files) }

    struct ManifestEntry {
        let path: String
        let sha256: String
        let bytes: Int
    }

    private static func entries(of files: [String: Data]) -> [ManifestEntry] {
        files.filter { $0.key != "v1/manifest.json" }.sorted { $0.key < $1.key }
            .map { ManifestEntry(path: $0.key, sha256: sha256Hex($0.value), bytes: $0.value.count) }
    }

    func clearRequests() { requests = [] }

    /// A file changes on the server; the manifest follows.
    func replace(_ path: String, with data: Data) { files[path] = data; publish() }

    func replace(_ path: String, _ old: String, with new: String) {
        let text = String(bytes: files[path, default: Data()], encoding: .utf8) ?? ""
        precondition(text.contains(old), "\(old) is not in \(path)")
        replace(path, with: Data(text.replacingOccurrences(of: old, with: new).utf8))
    }

    func remove(_ path: String) { files[path] = nil; publish() }

    /// The manifest announces the file but the bytes served are others (a truncated or tampered download).
    func serveWrongBytes(for path: String, _ data: Data = Data("{}".utf8)) { wrongBytes[path] = data }

    func stopServingWrongBytes() { wrongBytes = [:] }

    func makeUnreachable(_ path: String) { unreachable.insert(path) }

    func makeReachable() { unreachable = [] }

    /// A manifest that lists these paths with the right hash (to test hostile paths); the files are served too.
    func publishRaw(_ extra: [String: Data]) {
        for (path, data) in extra { files[path] = data }
        publish()
    }

    private func publish() { files["v1/manifest.json"] = Self.manifest(of: files) }

    private static func manifest(of files: [String: Data]) -> Data {
        let list = entries(of: files).map { ["path": $0.path, "sha256": $0.sha256, "bytes": $0.bytes] as [String: Any] }
        let manifest: [String: Any] = ["schemaVersion": 1, "generatedAt": "2026-12-10T09:59:15Z", "files": list]
        return try! JSONSerialization.data(withJSONObject: manifest, options: [.sortedKeys])
    }
}

/// A server, an empty cache directory (removed afterwards) and the store reading them.
final class SnapshotSandbox: @unchecked Sendable {
    let server: FakeSnapshotServer
    let directory: URL

    init() throws {
        server = try FakeSnapshotServer.fixture()
        directory = FileManager.default.temporaryDirectory.appending(path: "snapshot-\(UUID().uuidString)")
    }

    deinit { try? FileManager.default.removeItem(at: directory) }

    /// A store on the shared cache directory; `fetch` is the fake server unless given.
    func store(fetch: (@Sendable (URL) async throws -> Data)? = nil) -> SnapshotStore {
        SnapshotStore(baseURL: server.baseURL, directory: directory, fetch: fetch ?? server.fetch)
    }

    /// A store whose cache is already filled by one refresh from the server, plus the festival details asked for
    /// (a detail is cached only once someone opened it). The request log is cleared afterwards.
    func filledStore(cachingDetailsOf ids: [String] = []) async throws -> SnapshotStore {
        let store = store()
        _ = try await store.refresh()
        for id in ids { _ = try await SnapshotFestivalSource(store: store).festival(id: id) }
        await server.clearRequests()
        return store
    }
}
