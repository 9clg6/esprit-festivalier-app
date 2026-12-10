import Foundation
import EFDomain
import EFData

// Shared by AudienceMeter*Tests. Helper `temporaryDirectory` in FavoritesStoreTests.swift.

let audienceNoon = try! Date("2026-06-19T12:00:00Z", strategy: .iso8601)

/// What the Worker would be: records each call, can be told to fail, can run code while "sending".
final class RecordingAudienceSender: AudienceSender, @unchecked Sendable {
    struct Down: Error {}
    private let lock = NSLock()
    private var calls: [[AudienceEvent]] = []
    var fails = false
    var whileSending: (@Sendable () async -> Void)?

    var batches: [[AudienceEvent]] { lock.withLock { calls } }

    func send(_ events: [AudienceEvent]) async throws {
        lock.withLock { calls.append(events) }
        await whileSending?()
        if fails { throw Down() }
    }
}

func makeMeter(
    in directory: URL = temporaryDirectory(), sender: RecordingAudienceSender = RecordingAudienceSender(),
    now: @escaping @Sendable () -> Date = { audienceNoon }
) -> AudienceMeter {
    AudienceMeter(directory: directory, reads: ReadCounter(directory: directory, now: now), sender: sender, now: now)
}
