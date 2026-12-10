import Foundation
import Testing
import EFDomain
import EFData

// STORY-007: the store keeps a local copy of the nightly snapshot and downloads only what changed.

private let manifestPath = "v1/manifest.json"

@Suite struct SnapshotStoreTests {
    @Test func theFirstRefreshDownloadsTheManifestThenOnlyTheThreeTopLevelFiles() async throws {
        let sandbox = try SnapshotSandbox()
        let topLevel = ["v1/festivals.json", "v1/lineups.json", "v1/artists.json"]

        let downloaded = try await sandbox.store().refresh()

        #expect(downloaded == 3, "the manifest is not counted, the festival details are not downloaded")
        let requests = await sandbox.server.requests
        #expect(requests.first == manifestPath)
        #expect(Set(requests.dropFirst()) == Set(topLevel))
        #expect(requests.count == 4, "each file once")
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

    @Test func aCachedDetailWhoseHashChangedIsDownloadedAgain() async throws {
        let sandbox = try SnapshotSandbox()
        let store = try await sandbox.filledStore(cachingDetailsOf: ["hellfest"])
        await sandbox.server.replace("v1/festivals/hellfest.json", "\"name\": \"Hellfest\"", with: "\"name\": \"Hellfest 2027\"")

        let downloaded = try await store.refresh()

        #expect(downloaded == 1)
        #expect(await sandbox.server.requests == [manifestPath, "v1/festivals/hellfest.json"])
        let detail = try await SnapshotFestivalSource(store: sandbox.store(fetch: noSnapshotNetwork)).festival(id: "hellfest")
        #expect(detail.festival.name == "Hellfest 2027")
    }

    @Test func aTopLevelFileWhoseHashChangedIsDownloadedAgain() async throws {
        let sandbox = try SnapshotSandbox()
        let store = try await sandbox.filledStore()
        await sandbox.server.replace("v1/artists.json", "\"name\": \"Bring Me the Horizon\"", with: "\"name\": \"BMTH\"")

        let downloaded = try await store.refresh()

        #expect(downloaded == 1)
        #expect(await sandbox.server.requests == [manifestPath, "v1/artists.json"])
    }

    @Test func aChangedDetailThatWasNeverCachedIsNotDownloadedByARefresh() async throws {
        let sandbox = try SnapshotSandbox()
        let store = try await sandbox.filledStore(cachingDetailsOf: ["hellfest"])
        await sandbox.server.replace("v1/festivals/francofolies.json", "\"name\": \"Les Francofolies de La Rochelle\"", with: "\"name\": \"Les Francofolies 2027\"")

        let downloaded = try await store.refresh()

        #expect(downloaded == 0)
        #expect(await sandbox.server.requests == [manifestPath])
        // Opened later, it comes in its new version, checked against the new manifest.
        let detail = try await SnapshotFestivalSource(store: store).festival(id: "francofolies")
        #expect(detail.festival.name == "Les Francofolies 2027")
    }

    @Test func oneRefreshUpdatesEveryChangedCachedDetail() async throws {
        let sandbox = try SnapshotSandbox()
        let store = try await sandbox.filledStore(cachingDetailsOf: ["hellfest", "francofolies", "festival-celte-en-gevaudan"])
        await sandbox.server.replace("v1/festivals/hellfest.json", "\"name\": \"Hellfest\"", with: "\"name\": \"Hellfest 2027\"")
        await sandbox.server.replace("v1/festivals/francofolies.json", "\"name\": \"Les Francofolies de La Rochelle\"", with: "\"name\": \"Les Francofolies 2027\"")
        let celte = "v1/festivals/festival-celte-en-gevaudan.json"
        let celteName = try #require(try await SnapshotFestivalSource(store: sandbox.store(fetch: noSnapshotNetwork)).festival(id: "festival-celte-en-gevaudan").festival.name)
        await sandbox.server.replace(celte, "\"name\": \"\(celteName)\"", with: "\"name\": \"\(celteName) 2027\"")
        await sandbox.server.clearRequests()

        let downloaded = try await store.refresh()

        #expect(downloaded == 3)
        #expect(Set(await sandbox.server.requests) == [manifestPath, "v1/festivals/hellfest.json", "v1/festivals/francofolies.json", celte])
        let offline = SnapshotFestivalSource(store: sandbox.store(fetch: noSnapshotNetwork))
        #expect(try await offline.festival(id: "hellfest").festival.name == "Hellfest 2027")
        #expect(try await offline.festival(id: "francofolies").festival.name == "Les Francofolies 2027")
        #expect(try await offline.festival(id: "festival-celte-en-gevaudan").festival.name == "\(celteName) 2027")
    }

    @Test func aDetailNewInTheManifestIsNotDownloadedByARefresh() async throws {
        let sandbox = try SnapshotSandbox()
        let store = try await sandbox.filledStore()
        await sandbox.server.publishRaw(["v1/festivals/new-one.json": Data("{}".utf8)])

        let downloaded = try await store.refresh()

        #expect(downloaded == 0)
        #expect(await sandbox.server.requests == [manifestPath])
    }

    @Test func aFileWhoseBytesDoNotMatchTheManifestHashFailsTheRefreshAndReplacesNothing() async throws {
        let sandbox = try SnapshotSandbox()
        let store = try await sandbox.filledStore(cachingDetailsOf: ["francofolies"])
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

    @Test func aCachedDetailWhoseBytesDoNotMatchTheManifestHashFailsTheRefreshAndReplacesNothing() async throws {
        let sandbox = try SnapshotSandbox()
        let store = try await sandbox.filledStore(cachingDetailsOf: ["hellfest", "francofolies"])
        await sandbox.server.replace("v1/festivals/hellfest.json", "\"name\": \"Hellfest\"", with: "\"name\": \"Hellfest 2027\"")
        await sandbox.server.replace("v1/festivals/francofolies.json", "\"name\": \"Les Francofolies de La Rochelle\"", with: "\"name\": \"Les Francofolies 2027\"")
        await sandbox.server.serveWrongBytes(for: "v1/festivals/francofolies.json")

        await #expect(throws: (any Error).self) { _ = try await store.refresh() }

        let offline = SnapshotFestivalSource(store: sandbox.store(fetch: noSnapshotNetwork))
        #expect(try await offline.festival(id: "hellfest").festival.name == "Hellfest")
        #expect(try await offline.festival(id: "francofolies").festival.name == "Les Francofolies de La Rochelle")
    }

    @Test func aFailedRefreshLeavesTheManifestAloneSoTheNextRefreshFetchesTheChangedFilesAgain() async throws {
        let sandbox = try SnapshotSandbox()
        let store = try await sandbox.filledStore(cachingDetailsOf: ["hellfest"])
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
        let store = try await sandbox.filledStore(cachingDetailsOf: ["hellfest"])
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
        let store = try await sandbox.filledStore(cachingDetailsOf: ["francofolies"])
        await sandbox.server.remove("v1/festivals/francofolies.json")

        _ = try await store.refresh()

        await #expect(throws: SourceError.festivalNotFound("francofolies")) {
            _ = try await SnapshotFestivalSource(store: sandbox.store(fetch: noSnapshotNetwork)).festival(id: "francofolies")
        }
    }
}
