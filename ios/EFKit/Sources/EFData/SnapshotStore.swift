import CryptoKit
import EFDomain
import Foundation

/// The decoder of every catalog JSON (demo and snapshot): ISO 8601 dates, offsets such as +02:00 included.
let catalogDecoder: JSONDecoder = {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return decoder
}()

private struct Manifest: Decodable {
    struct Entry: Decodable { let path: String; let sha256: String }
    let files: [Entry]
}

/// A local copy of the nightly snapshot (`v1/manifest.json` and the files it lists). A refresh downloads the three
/// top-level files and the cached festival details whose sha256 changed (a few at a time), checks each one, and
/// replaces nothing unless all are good. Other details come one by one when opened. The local manifest is written
/// last, so an interrupted refresh is simply redone.
public actor SnapshotStore {
    private static let manifestPath = "v1/manifest.json"
    private static let topLevel: Set = ["v1/festivals.json", "v1/lineups.json", "v1/artists.json"]
    private static let maxConcurrentDownloads = 8
    private let baseURL: URL
    private let directory: URL
    private let fetch: @Sendable (URL) async throws -> Data
    private var running: Task<Int, any Error>?

    public init(baseURL: URL, directory: URL, fetch: @escaping @Sendable (URL) async throws -> Data) {
        self.baseURL = baseURL
        self.directory = directory
        self.fetch = fetch
    }

    /// Brings the local copy up to date; returns the number of data files downloaded (the manifest is not counted).
    public func refresh() async throws -> Int {
        if let running { return try await running.value }
        let task = Task { try await download() }
        running = task
        defer { running = nil }
        return try await task.value
    }

    /// The bytes of a file the snapshot holds: cached, else downloaded alone (hash from the local manifest);
    /// nil if the snapshot does not list it. An empty cache waits for a first refresh.
    func data(_ path: String) async throws -> Data? {
        if local(Self.manifestPath) == nil { _ = try await refresh() }
        if let cached = local(path) { return cached }
        guard let entry = localManifest().first(where: { $0.path == path }) else { return nil }
        let data = try await verified(entry)
        try write(data, to: path)
        return data
    }

    private func local(_ path: String) -> Data? {
        try? Data(contentsOf: directory.appending(path: path))
    }

    private func localManifest() -> [Manifest.Entry] {
        local(Self.manifestPath).flatMap { try? catalogDecoder.decode(Manifest.self, from: $0) }?.files ?? []
    }

    private func verified(_ entry: Manifest.Entry) async throws -> Data {
        let data = try await fetch(baseURL.appending(path: entry.path))
        guard Self.sha256(data) == entry.sha256.lowercased() else { throw URLError(.cannotParseResponse) }
        return data
    }

    private func download() async throws -> Int {
        let remoteBytes = try await fetch(baseURL.appending(path: Self.manifestPath))
        let remote = try catalogDecoder.decode(Manifest.self, from: remoteBytes)
        let known = Dictionary(localManifest().map { ($0.path, $0.sha256) }, uniquingKeysWith: { $1 })
        for entry in remote.files where !isInside(entry.path) { throw CocoaError(.fileWriteInvalidFileName) }
        // The top-level files, and the details already cached; any other detail waits until it is opened.
        let wanted = remote.files.filter {
            let changed = known[$0.path] != $0.sha256
            let cached = local($0.path) != nil
            return Self.topLevel.contains($0.path) ? changed || !cached : changed && cached
        }

        // The few files wanted are downloaded and checked in memory first: a bad file replaces nothing.
        let downloaded = try await withThrowingTaskGroup(of: (String, Data).self) { group in
            var iterator = wanted.makeIterator()
            var done: [(path: String, data: Data)] = []
            func next() {
                guard let entry = iterator.next() else { return }
                group.addTask { (entry.path, try await self.verified(entry)) }
            }
            for _ in 0..<Self.maxConcurrentDownloads { next() }
            while let file = try await group.next() { done.append(file); next() }
            return done
        }
        for file in downloaded { try write(file.data, to: file.path) }
        for gone in Set(known.keys).subtracting(remote.files.map(\.path)) {
            try? FileManager.default.removeItem(at: directory.appending(path: gone))
        }
        try write(remoteBytes, to: Self.manifestPath)
        return downloaded.count
    }

    private func isInside(_ path: String) -> Bool {
        // Both sides standardized now: standardizing drops "/private" only once the path exists.
        directory.appending(path: path).standardizedFileURL.path.hasPrefix(directory.standardizedFileURL.path + "/")
    }

    private func write(_ data: Data, to path: String) throws {
        let file = directory.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
    }

    private static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

/// A catalog file of the snapshot, decoded.
extension SnapshotStore {
    func decode<T: Decodable>(_ type: T.Type, _ path: String) async throws -> T? {
        guard let data = try await data(path) else { return nil }
        return try catalogDecoder.decode(T.self, from: data)
    }
}

public struct SnapshotFestivalSource: FestivalSource {
    private let store: SnapshotStore
    public init(store: SnapshotStore) { self.store = store }

    // ponytail: the snapshot is whole, so `updatedSince` is ignored.
    public func festivals(updatedSince: Date?) async throws -> [Festival] {
        try await store.decode([Festival].self, "v1/festivals.json") ?? []
    }

    public func festival(id: Festival.ID) async throws -> FestivalDetail {
        let path = "v1/festivals/\(id).json"
        guard !id.contains("/"), let detail = try await store.decode(FestivalDetail.self, path) else {
            throw SourceError.festivalNotFound(id)
        }
        return detail
    }
}

public struct SnapshotLineupSource: LineupSource {
    private let store: SnapshotStore
    public init(store: SnapshotStore) { self.store = store }

    public func lineups() async throws -> [Lineup] {
        try await store.decode([Lineup].self, "v1/lineups.json") ?? []
    }
}

public struct SnapshotArtistSource: ArtistSource {
    private let store: SnapshotStore
    public init(store: SnapshotStore) { self.store = store }

    /// Unknown ids are ignored.
    public func artists(ids: [Artist.ID]) async throws -> [Artist] {
        let wanted = Set(ids)
        return try await store.decode([Artist].self, "v1/artists.json")?.filter { wanted.contains($0.id) } ?? []
    }
}
