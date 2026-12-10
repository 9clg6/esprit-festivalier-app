import Foundation
import Testing
import EFDomain
import EFData

// STORY-007: the store keeps a local copy of the nightly snapshot and downloads only what changed.

private let manifestPath = "v1/manifest.json"

@Suite struct SnapshotStoreTests {
    @Test func theFirstRefreshDownloadsTheManifestThenEveryListedFile() async throws {
        let sandbox = try SnapshotSandbox()
        let listed = await sandbox.server.manifestFiles.map(\.path)
        try #require(listed.count == 6, "fixture: festivals, lineups, artists and 3 festival details")

        let downloaded = try await sandbox.store().refresh()

        #expect(downloaded == listed.count)
        let requests = await sandbox.server.requests
        #expect(requests.first == manifestPath)
        #expect(Set(requests.dropFirst()) == Set(listed))
        #expect(requests.count == listed.count + 1, "each file once")
    }

    @Test func aSecondRefreshOfTheSameSnapshotDownloadsOnlyTheManifest() async throws {
        let sandbox = try SnapshotSandbox()
        let store = try await sandbox.filledStore()

        let downloaded = try await store.refresh()

        #expect(downloaded == 0)
        #expect(await sandbox.server.requests == [manifestPath])
    }

    @Test func aFreshStoreOnTheSameDirectoryKeepsTheCache() async throws {
        let sandbox = try SnapshotSandbox()
        _ = try await sandbox.filledStore()
        await sandbox.server.clearRequests()

        let downloaded = try await sandbox.store().refresh()

        #expect(downloaded == 0)
        #expect(await sandbox.server.requests == [manifestPath])
    }

    @Test func onlyTheFilesWhoseHashChangedAreDownloaded() async throws {
        let sandbox = try SnapshotSandbox()
        let store = try await sandbox.filledStore()
        await sandbox.server.replace("v1/festivals/hellfest.json", "\"name\": \"Hellfest\"", with: "\"name\": \"Hellfest 2027\"")

        let downloaded = try await store.refresh()

        #expect(downloaded == 1)
        #expect(await sandbox.server.requests == [manifestPath, "v1/festivals/hellfest.json"])
        let detail = try await SnapshotFestivalSource(store: store).festival(id: "hellfest")
        #expect(detail.festival.name == "Hellfest 2027")
    }

    @Test func aFileNewInTheManifestIsDownloaded() async throws {
        let sandbox = try SnapshotSandbox()
        let store = try await sandbox.filledStore()
        await sandbox.server.publishRaw(["v1/festivals/new-one.json": Data("{}".utf8)])

        let downloaded = try await store.refresh()

        #expect(downloaded == 1)
        #expect(await sandbox.server.requests == [manifestPath, "v1/festivals/new-one.json"])
    }

    @Test func aFileWhoseBytesDoNotMatchTheManifestHashFailsTheRefreshAndReplacesNothing() async throws {
        let sandbox = try SnapshotSandbox()
        let store = try await sandbox.filledStore()
        // Both files change; the first one is served right, the second one is corrupted.
        await sandbox.server.replace("v1/festivals/francofolies.json", "\"name\": \"Les Francofolies de La Rochelle\"", with: "\"name\": \"Les Francofolies 2027\"")
        await sandbox.server.replace("v1/lineups.json", "hellfest", with: "hellfest")
        await sandbox.server.replace("v1/artists.json", "\"name\": \"Bring Me the Horizon\"", with: "\"name\": \"BMTH\"")
        await sandbox.server.serveWrongBytes(for: "v1/artists.json")

        await #expect(throws: (any Error).self) { _ = try await store.refresh() }

        // The copy on the phone is still the previous snapshot, the valid file included.
        let source = SnapshotFestivalSource(store: sandbox.store(fetch: noSnapshotNetwork))
        #expect(try await source.festival(id: "francofolies").festival.name == "Les Francofolies de La Rochelle")
        let artists = try await SnapshotArtistSource(store: sandbox.store(fetch: noSnapshotNetwork)).artists(ids: ["bring-me-the-horizon"])
        #expect(artists.first?.name == "Bring Me the Horizon")
    }

    @Test func aFailedRefreshLeavesTheManifestAloneSoTheNextRefreshFetchesTheChangedFilesAgain() async throws {
        let sandbox = try SnapshotSandbox()
        let store = try await sandbox.filledStore()
        await sandbox.server.replace("v1/festivals/hellfest.json", "\"name\": \"Hellfest\"", with: "\"name\": \"Hellfest 2027\"")
        await sandbox.server.replace("v1/artists.json", "\"name\": \"Bring Me the Horizon\"", with: "\"name\": \"BMTH\"")
        await sandbox.server.serveWrongBytes(for: "v1/artists.json")
        _ = try? await store.refresh()
        await sandbox.server.stopServingWrongBytes()
        await sandbox.server.clearRequests()

        let downloaded = try await store.refresh()

        #expect(downloaded == 2, "the local manifest is written last: it still describes the old files")
        #expect(Set(await sandbox.server.requests) == [manifestPath, "v1/festivals/hellfest.json", "v1/artists.json"])
    }

    @Test func aNetworkFailureWhileRefreshingKeepsTheExistingCache() async throws {
        let sandbox = try SnapshotSandbox()
        let store = try await sandbox.filledStore()
        await sandbox.server.replace("v1/lineups.json", "2026-11-24T09:00:00Z", with: "2026-12-01T09:00:00Z")
        await sandbox.server.makeUnreachable("v1/lineups.json")

        await #expect(throws: (any Error).self) { _ = try await store.refresh() }

        let lineups = try await SnapshotLineupSource(store: sandbox.store(fetch: noSnapshotNetwork)).lineups()
        #expect(lineups.map(\.festivalId).contains("hellfest"))
        let hellfest = try await SnapshotFestivalSource(store: sandbox.store(fetch: noSnapshotNetwork)).festival(id: "hellfest")
        #expect(hellfest.festival.name == "Hellfest")
    }

    @Test func noManifestAtAllLeavesTheCacheIntact() async throws {
        let sandbox = try SnapshotSandbox()
        let store = try await sandbox.filledStore()
        await sandbox.server.makeUnreachable(manifestPath)

        await #expect(throws: (any Error).self) { _ = try await store.refresh() }

        #expect(try await SnapshotFestivalSource(store: sandbox.store(fetch: noSnapshotNetwork)).festivals(updatedSince: nil).count == 3)
    }

    @Test func aFirstRefreshThatFailsLeavesNoCacheBehind() async throws {
        let sandbox = try SnapshotSandbox()
        await sandbox.server.makeUnreachable("v1/artists.json")

        await #expect(throws: (any Error).self) { _ = try await sandbox.store().refresh() }

        await #expect(throws: (any Error).self) {
            _ = try await SnapshotFestivalSource(store: sandbox.store(fetch: noSnapshotNetwork)).festivals(updatedSince: nil)
        }
    }

    @Test func aManifestPathLeavingTheCacheDirectoryIsRefusedAndWritesNothing() async throws {
        let sandbox = try SnapshotSandbox()
        let escaped = sandbox.directory.deletingLastPathComponent().appending(path: "escaped-\(UUID().uuidString).json")
        await sandbox.server.publishRaw(["v1/../../\(escaped.lastPathComponent)": Data("{}".utf8)])
        defer { try? FileManager.default.removeItem(at: escaped) }

        await #expect(throws: (any Error).self) { _ = try await sandbox.store().refresh() }

        #expect(!FileManager.default.fileExists(atPath: escaped.path))
    }

    @Test func aFestivalDroppedFromTheSnapshotIsNoLongerServed() async throws {
        let sandbox = try SnapshotSandbox()
        let store = try await sandbox.filledStore()
        await sandbox.server.remove("v1/festivals/francofolies.json")

        _ = try await store.refresh()

        await #expect(throws: SourceError.festivalNotFound("francofolies")) {
            _ = try await SnapshotFestivalSource(store: sandbox.store(fetch: noSnapshotNetwork)).festival(id: "francofolies")
        }
    }
}
