import Foundation
import Testing
import EFDomain
import EFData

// STORY-007: the sources answer from the store's cache; only an empty cache waits for a first refresh.

@Suite struct SnapshotFestivalSourceTests {
    @Test func theListHoldsTheFestivalsOfTheIndexIncludingTheOnesKnownByASeasonOnly() async throws {
        let sandbox = try SnapshotSandbox()

        let festivals = try await SnapshotFestivalSource(store: sandbox.filledStore()).festivals(updatedSince: nil)

        #expect(Set(festivals.map(\.id)) == ["hellfest", "francofolies", "festival-celte-en-gevaudan"])
        #expect(festivals.first { $0.id == "hellfest" }?.city == "Clisson")
    }

    @Test func aFestivalDetailKeepsItsDatesStagesPerformancesAndPracticalInfo() async throws {
        let sandbox = try SnapshotSandbox()

        let detail = try await SnapshotFestivalSource(store: sandbox.filledStore()).festival(id: "hellfest")

        #expect(detail.festival.name == "Hellfest")
        #expect(detail.festival.startDate == ISO8601DateFormatter().date(from: "2027-06-17T00:00:00+02:00"))
        #expect(detail.stages.count == 3)
        #expect(detail.performances.count == 4)
        #expect(detail.performances.first?.artistId == "bring-me-the-horizon")
        #expect(detail.summary?.hasPrefix("Le Hellfest réunit à Clisson") == true)
        #expect(!detail.practicalInfo.isEmpty)
    }

    @Test func aPartnerFestivalKeepsItsPartnerExtras() async throws {
        let sandbox = try SnapshotSandbox()

        let detail = try await SnapshotFestivalSource(store: sandbox.filledStore()).festival(id: "francofolies")

        #expect(detail.festival.partner?.tier == .reseaux)
        #expect(detail.festival.partner?.offer?.title == "Offre de démonstration")
    }

    @Test func aFestivalKnownByASeasonOnlyHasAReadableDetail() async throws {
        let sandbox = try SnapshotSandbox()

        let detail = try await SnapshotFestivalSource(store: sandbox.filledStore()).festival(id: "festival-celte-en-gevaudan")

        #expect(detail.festival.id == "festival-celte-en-gevaudan")
        #expect(detail.performances.isEmpty)
    }

    @Test func anUnknownIdIsNotFoundAndAsksNothingFromTheNetwork() async throws {
        let sandbox = try SnapshotSandbox()
        let store = try await sandbox.filledStore()

        await #expect(throws: SourceError.festivalNotFound("no-such-festival")) {
            _ = try await SnapshotFestivalSource(store: store).festival(id: "no-such-festival")
        }
        #expect(await sandbox.server.requests.isEmpty)
    }

    @Test func anIdThatLooksLikeAPathIsJustNotFound() async throws {
        let sandbox = try SnapshotSandbox()

        await #expect(throws: SourceError.festivalNotFound("../lineups")) {
            _ = try await SnapshotFestivalSource(store: sandbox.filledStore()).festival(id: "../lineups")
        }
    }

    @Test func anEmptyCacheWaitsForTheFirstRefreshThenAnswers() async throws {
        let sandbox = try SnapshotSandbox()

        let festivals = try await SnapshotFestivalSource(store: sandbox.store()).festivals(updatedSince: nil)

        #expect(festivals.count == 3)
        #expect(await sandbox.server.requests.first == "v1/manifest.json")
    }

    @Test func aDetailNeverCachedIsDownloadedAloneThenCached() async throws {
        let sandbox = try SnapshotSandbox()
        let store = try await sandbox.filledStore()
        let source = SnapshotFestivalSource(store: store)

        let detail = try await source.festival(id: "hellfest")

        #expect(detail.festival.name == "Hellfest")
        #expect(await sandbox.server.requests == ["v1/festivals/hellfest.json"], "no manifest, no other file")
        await sandbox.server.clearRequests()
        #expect(try await source.festival(id: "hellfest").festival.name == "Hellfest")
        #expect(await sandbox.server.requests.isEmpty)
    }

    @Test func aDetailWhoseBytesDoNotMatchTheManifestHashIsRefusedAndNotCached() async throws {
        let sandbox = try SnapshotSandbox()
        let source = SnapshotFestivalSource(store: try await sandbox.filledStore())
        await sandbox.server.serveWrongBytes(for: "v1/festivals/hellfest.json")

        await #expect(throws: (any Error).self) { _ = try await source.festival(id: "hellfest") }

        await sandbox.server.stopServingWrongBytes()
        await sandbox.server.clearRequests()
        #expect(try await source.festival(id: "hellfest").festival.name == "Hellfest")
        #expect(await sandbox.server.requests == ["v1/festivals/hellfest.json"], "the bad bytes were not kept")
    }

    @Test func aDetailThatCannotBeDownloadedIsAnErrorAndTheOtherFestivalsStillWork() async throws {
        let sandbox = try SnapshotSandbox()
        let source = SnapshotFestivalSource(store: try await sandbox.filledStore())
        await sandbox.server.makeUnreachable("v1/festivals/hellfest.json")

        await #expect(throws: (any Error).self) { _ = try await source.festival(id: "hellfest") }

        #expect(try await source.festivals(updatedSince: nil).count == 3)
    }

    @Test func anEmptyCacheAndNoNetworkIsAnError() async throws {
        let sandbox = try SnapshotSandbox()

        await #expect(throws: (any Error).self) {
            _ = try await SnapshotFestivalSource(store: sandbox.store(fetch: noSnapshotNetwork)).festivals(updatedSince: nil)
        }
    }

    @Test func aCachedDetailAnswersWithoutAnyNetworkCall() async throws {
        let sandbox = try SnapshotSandbox()
        _ = try await sandbox.filledStore(cachingDetailsOf: ["hellfest"])
        let source = SnapshotFestivalSource(store: sandbox.store())

        #expect(try await source.festivals(updatedSince: nil).count == 3)
        #expect(try await source.festival(id: "hellfest").festival.name == "Hellfest")
        #expect(await sandbox.server.requests.isEmpty)
    }

    @Test func aFilledCacheStillAnswersWhenTheNetworkIsDown() async throws {
        let sandbox = try SnapshotSandbox()
        _ = try await sandbox.filledStore()

        let festivals = try await SnapshotFestivalSource(store: sandbox.store(fetch: noSnapshotNetwork)).festivals(updatedSince: nil)

        #expect(festivals.count == 3)
    }

    @Test func aRefreshShowsInTheNextAnswer() async throws {
        let sandbox = try SnapshotSandbox()
        let store = try await sandbox.filledStore()
        await sandbox.server.replace("v1/festivals.json", "\"name\": \"Hellfest\"", with: "\"name\": \"Hellfest 2027\"")
        _ = try await store.refresh()

        let festivals = try await SnapshotFestivalSource(store: store).festivals(updatedSince: nil)

        #expect(festivals.first { $0.id == "hellfest" }?.name == "Hellfest 2027")
    }
}

@Suite struct SnapshotLineupSourceTests {
    @Test func theLineupsKeepTheirFestivalDateAndArtists() async throws {
        let sandbox = try SnapshotSandbox()

        let lineups = try await SnapshotLineupSource(store: sandbox.filledStore()).lineups()

        #expect(Set(lineups.map(\.festivalId)) == ["hellfest", "francofolies"])
        let hellfest = try #require(lineups.first { $0.festivalId == "hellfest" })
        #expect(hellfest.announcedOn == ISO8601DateFormatter().date(from: "2026-11-24T09:00:00Z"))
        #expect(hellfest.artistIds.first == "bring-me-the-horizon")
    }

    @Test func anEmptyCacheWaitsForTheFirstRefresh() async throws {
        let sandbox = try SnapshotSandbox()

        let lineups = try await SnapshotLineupSource(store: sandbox.store()).lineups()

        #expect(lineups.count == 2)
    }

    @Test func aFilledCacheAnswersWithoutAnyNetworkCall() async throws {
        let sandbox = try SnapshotSandbox()
        _ = try await sandbox.filledStore()

        let lineups = try await SnapshotLineupSource(store: sandbox.store(fetch: noSnapshotNetwork)).lineups()

        #expect(lineups.count == 2)
    }
}

@Suite struct SnapshotArtistSourceTests {
    @Test func askingForSomeArtistsReturnsThoseOnlyAndIgnoresUnknownIds() async throws {
        let sandbox = try SnapshotSandbox()
        let source = SnapshotArtistSource(store: try await sandbox.filledStore())

        let artists = try await source.artists(ids: ["bring-me-the-horizon", "no-such-artist"])

        #expect(artists.map(\.id) == ["bring-me-the-horizon"])
        #expect(artists.first?.name == "Bring Me the Horizon")
    }

    @Test func anArtistKeepsItsPhotoWithItsCredit() async throws {
        let sandbox = try SnapshotSandbox()
        let source = SnapshotArtistSource(store: try await sandbox.filledStore())

        let artist = try #require(try await source.artists(ids: ["bring-me-the-horizon"]).first)

        #expect(artist.photo != nil)
        #expect(artist.bio?.isEmpty == false)
    }

    @Test func noIdGivesNoArtist() async throws {
        let sandbox = try SnapshotSandbox()

        #expect(try await SnapshotArtistSource(store: sandbox.filledStore()).artists(ids: []).isEmpty)
    }

    @Test func anEmptyCacheWaitsForTheFirstRefresh() async throws {
        let sandbox = try SnapshotSandbox()

        let artists = try await SnapshotArtistSource(store: sandbox.store()).artists(ids: ["bring-me-the-horizon"])

        #expect(artists.count == 1)
    }

    @Test func aFilledCacheAnswersWithoutAnyNetworkCall() async throws {
        let sandbox = try SnapshotSandbox()
        _ = try await sandbox.filledStore()

        let artists = try await SnapshotArtistSource(store: sandbox.store(fetch: noSnapshotNetwork)).artists(ids: ["bring-me-the-horizon"])

        #expect(artists.count == 1)
    }
}
