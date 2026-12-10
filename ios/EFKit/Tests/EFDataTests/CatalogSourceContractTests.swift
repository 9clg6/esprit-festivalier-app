import Foundation
import Testing
import EFDomain
import EFData

// NFR-008: the screens only see `any FestivalSource`, `any LineupSource`, `any ArtistSource`. One set of checks
// runs against the bundled demo and against the nightly snapshot (the trimmed real files).

struct CatalogSources: Sendable {
    let festivals: any FestivalSource
    let lineups: any LineupSource
    let artists: any ArtistSource
    /// Keeps the temporary cache directory alive.
    let sandbox: SnapshotSandbox?
}

enum CatalogUnderTest: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case mock
    case snapshot

    var testDescription: String { rawValue }

    func make() async throws -> CatalogSources {
        switch self {
        case .mock:
            return CatalogSources(festivals: MockFestivalSource(), lineups: MockLineupSource(), artists: MockArtistSource(), sandbox: nil)
        case .snapshot:
            let sandbox = try SnapshotSandbox()
            let store = try await sandbox.filledStore()
            return CatalogSources(
                festivals: SnapshotFestivalSource(store: store), lineups: SnapshotLineupSource(store: store),
                artists: SnapshotArtistSource(store: store), sandbox: sandbox)
        }
    }
}

@Suite struct CatalogSourceContractTests {
    private func listed(_ sources: CatalogSources) async throws -> [Festival] {
        let festivals = try await sources.festivals.festivals(updatedSince: nil)
        try #require(!festivals.isEmpty, "no festival")
        return festivals
    }

    @Test(arguments: CatalogUnderTest.allCases)
    func everyListedFestivalIsUniqueAndHasAReadableDetailOfItsOwn(_ subject: CatalogUnderTest) async throws {
        let sources = try await subject.make()
        let festivals = try await listed(sources)

        #expect(Set(festivals.map(\.id)).count == festivals.count)
        for festival in festivals {
            let detail = try await sources.festivals.festival(id: festival.id)
            #expect(detail.festival.id == festival.id)
            #expect(detail.festival.name == festival.name)
        }
    }

    @Test(arguments: CatalogUnderTest.allCases)
    func anUnknownFestivalIsNotFound(_ subject: CatalogUnderTest) async throws {
        let sources = try await subject.make()

        await #expect(throws: SourceError.festivalNotFound("no-such-festival")) {
            _ = try await sources.festivals.festival(id: "no-such-festival")
        }
    }

    @Test(arguments: CatalogUnderTest.allCases)
    func stagesAndPerformancesBelongToTheirFestivalAndStages(_ subject: CatalogUnderTest) async throws {
        let sources = try await subject.make()

        for festival in try await listed(sources) {
            let detail = try await sources.festivals.festival(id: festival.id)
            let stageIds = Set(detail.stages.map(\.id))
            for stage in detail.stages { #expect(stage.festivalId == festival.id, "stage \(stage.id)") }
            for performance in detail.performances {
                #expect(performance.festivalId == festival.id, "performance \(performance.id)")
                #expect(stageIds.contains(performance.stageId), "performance \(performance.id) on an unknown stage")
                #expect(performance.start <= performance.end, "performance \(performance.id)")
            }
        }
    }

    @Test(arguments: CatalogUnderTest.allCases)
    func everyLineupIsOfAListedFestivalAndNamesKnownArtists(_ subject: CatalogUnderTest) async throws {
        let sources = try await subject.make()
        let festivalIds = Set(try await listed(sources).map(\.id))
        let lineups = try await sources.lineups.lineups()
        try #require(!lineups.isEmpty, "no lineup")
        let wanted = lineups.flatMap(\.artistIds)
        let known = Set(try await sources.artists.artists(ids: Array(Set(wanted))).map(\.id))

        for lineup in lineups {
            #expect(festivalIds.contains(lineup.festivalId), "unknown festival \(lineup.festivalId)")
            #expect(!lineup.artistIds.isEmpty, "lineup of \(lineup.festivalId) is empty")
        }
        for artistId in wanted { #expect(known.contains(artistId), "unknown artist \(artistId)") }
    }

    @Test(arguments: CatalogUnderTest.allCases)
    func everyPerformanceIsGivenByAKnownArtist(_ subject: CatalogUnderTest) async throws {
        let sources = try await subject.make()
        var wanted: [Artist.ID] = []
        for festival in try await listed(sources) {
            wanted += try await sources.festivals.festival(id: festival.id).performances.map(\.artistId)
        }
        try #require(!wanted.isEmpty, "no performance")
        let known = Set(try await sources.artists.artists(ids: Array(Set(wanted))).map(\.id))

        for artistId in wanted { #expect(known.contains(artistId), "unknown artist \(artistId)") }
    }

    @Test(arguments: CatalogUnderTest.allCases)
    func askingForArtistsReturnsOnlyTheAskedOnesAndIgnoresUnknownIds(_ subject: CatalogUnderTest) async throws {
        let sources = try await subject.make()
        let lineups = try await sources.lineups.lineups()
        let asked = Array(Set(lineups.flatMap(\.artistIds)).prefix(2))
        try #require(asked.count == 2)

        let artists = try await sources.artists.artists(ids: asked + ["no-such-artist"])

        #expect(Set(artists.map(\.id)) == Set(asked))
        #expect(try await sources.artists.artists(ids: []).isEmpty)
    }
}
