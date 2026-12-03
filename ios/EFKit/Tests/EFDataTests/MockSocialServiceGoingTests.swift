import Foundation
import Testing
import EFDomain
import EFData

// STORY-068, "J'y vais !" part. FR-037: works without an account and offline, the state is kept on
// the device. ADR-008 §5: `going.json` (same shape as favorites.json), `reset` and `reload` for the
// account deletion, an unreadable file reads as empty like FavoritesStore.

@Suite struct MockSocialServiceGoingTests {
    @Test func nobodyGoesAnywhereAtFirst() async throws {
        let service = makeSocial(in: temporaryDirectory())

        #expect(try await service.going().isEmpty)
    }

    @Test func sayingIGoRemembersTheFestivalWithoutAnyAccount() async throws {
        let service = makeSocial(in: temporaryDirectory())

        try await service.setGoing(true, festival: "hellfest")

        let entries = try await service.going()
        #expect(entries.map(\.festivalId) == ["hellfest"])
        #expect(entries.first?.deleted == false)
    }

    @Test func sayingIGoTwiceChangesNothing() async throws {
        let service = makeSocial(in: temporaryDirectory())
        try await service.setGoing(true, festival: "hellfest")
        let first = try await service.going()

        try await service.setGoing(true, festival: "hellfest")

        #expect(try await service.going() == first)
    }

    @Test func noLongerGoingKeepsATombstoneSoRemovedIsNotNeverSet() async throws {
        let service = makeSocial(in: temporaryDirectory())
        try await service.setGoing(true, festival: "hellfest")

        try await service.setGoing(false, festival: "hellfest")

        let entry = try #require(try await service.going().first { $0.festivalId == "hellfest" })
        #expect(entry.deleted)
    }

    @Test func noLongerGoingTwiceChangesNothing() async throws {
        let service = makeSocial(in: temporaryDirectory())
        try await service.setGoing(true, festival: "hellfest")
        try await service.setGoing(false, festival: "hellfest")
        let first = try await service.going()

        try await service.setGoing(false, festival: "hellfest")

        #expect(try await service.going() == first)
    }

    @Test func noLongerGoingToAFestivalNeverSetWritesNothing() async throws {
        let directory = temporaryDirectory()
        let service = makeSocial(in: directory)

        try await service.setGoing(false, festival: "hellfest")

        #expect(try await service.going().isEmpty)
    }

    @Test func goingAgainAfterRemovingIsGoingAgain() async throws {
        let service = makeSocial(in: temporaryDirectory())
        try await service.setGoing(true, festival: "hellfest")
        try await service.setGoing(false, festival: "hellfest")

        try await service.setGoing(true, festival: "hellfest")

        let live = try await service.going().filter { $0.festivalId == "hellfest" && !$0.deleted }
        #expect(live.count == 1)
    }

    @Test func festivalsAreIndependent() async throws {
        let service = makeSocial(in: temporaryDirectory())

        try await service.setGoing(true, festival: "hellfest")
        try await service.setGoing(true, festival: "vieilles-charrues")
        try await service.setGoing(false, festival: "hellfest")

        let live = try await service.going().filter { !$0.deleted }.map(\.festivalId)
        #expect(live == ["vieilles-charrues"])
    }

    @Test func theStateIsWrittenInGoingJsonLikeFavorites() async throws {
        let directory = temporaryDirectory()
        let service = makeSocial(in: directory)

        try await service.setGoing(true, festival: "hellfest")

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let stored = try decoder.decode([GoingEntry].self, from: Data(contentsOf: goingFile(in: directory)))
        #expect(stored.map(\.festivalId) == ["hellfest"])
        #expect(stored.first?.deleted == false)
    }

    @Test func theStateSurvivesANewInstanceOnTheSameDirectory() async throws {
        let directory = temporaryDirectory()
        try await makeSocial(in: directory).setGoing(true, festival: "hellfest")

        let relaunched = makeSocial(in: directory)

        #expect(try await relaunched.going().map(\.festivalId) == ["hellfest"])
    }

    @Test func theStateDoesNotDependOnWhoIsSignedIn() async throws {
        let directory = temporaryDirectory()
        try await makeSocial(in: directory).setGoing(true, festival: "hellfest")
        let signedIn = try await makeSocial(in: directory, auth: signedInAuth(in: directory)).going()

        #expect(signedIn.map(\.festivalId) == ["hellfest"])
    }

    // MARK: Unreadable file, reset and reload

    @Test func anUnreadableGoingFileGivesAnEmptyStateAndTheServiceStillWorks() async throws {
        let directory = temporaryDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let unreadable = Data("{ not json".utf8)
        try unreadable.write(to: goingFile(in: directory))
        let service = makeSocial(in: directory)

        #expect(try await service.going().isEmpty)
        try await service.setGoing(true, festival: "hellfest")

        #expect(try await service.going().map(\.festivalId) == ["hellfest"])
        #expect(try Data(contentsOf: directory.appending(path: "going.corrupt.json")) == unreadable)
    }

    @Test func anEmptyGoingFileGivesAnEmptyState() async throws {
        let directory = temporaryDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data().write(to: goingFile(in: directory))

        #expect(try await makeSocial(in: directory).going().isEmpty)
    }

    @Test func resetForgetsWhatIsInMemoryBeforeTheFilesAreErased() async throws {
        let service = makeSocial(in: temporaryDirectory())
        try await service.setGoing(true, festival: "hellfest")

        await service.reset()

        #expect(try await service.going().isEmpty)
    }

    @Test func afterTheAccountDeletionErasedTheFilesReloadGivesAnEmptyState() async throws {
        let directory = temporaryDirectory()
        let service = makeSocial(in: directory)
        try await service.setGoing(true, festival: "hellfest")

        await service.reset()
        try FileManager.default.removeItem(at: directory)
        await service.reload()

        #expect(try await service.going().isEmpty)
        #expect(try await makeSocial(in: directory).going().isEmpty)
    }

    @Test func reloadShowsWhatIsOnDisk() async throws {
        let directory = temporaryDirectory()
        let service = makeSocial(in: directory)
        try await makeSocial(in: directory).setGoing(true, festival: "hellfest")

        await service.reload()

        #expect(try await service.going().map(\.festivalId) == ["hellfest"])
    }

    @Test func afterAResetTheServiceKeepsWorking() async throws {
        let directory = temporaryDirectory()
        let service = makeSocial(in: directory)
        try await service.setGoing(true, festival: "hellfest")
        await service.reset()

        try await service.setGoing(true, festival: "vieilles-charrues")

        #expect(try await makeSocial(in: directory).going().filter { !$0.deleted }.map(\.festivalId)
            == ["vieilles-charrues"])
    }
}
