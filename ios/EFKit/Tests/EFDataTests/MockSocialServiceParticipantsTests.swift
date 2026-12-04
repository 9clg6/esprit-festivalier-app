import Foundation
import Testing
import EFDomain
import EFData

// STORY-068, participants part. FR-043 and ADR-008 §3 rules 5 and 12, §5 "Deterministe":
// no randomness, no clock in `total`; `isDemo` is true; without a profile only the total comes
// back (never a name); `total` counts me when I go.

@Suite struct MockSocialServiceParticipantsTests {
    @Test func theTotalIsTheSameAfterARelaunchOnAnotherDirectoryAndAnotherDay() async throws {
        let ids = try await demoFestivalIDs()
        let first = makeSocial(in: temporaryDirectory(), clock: SteppingClock())
        let later = makeSocial(in: temporaryDirectory(), clock: SteppingClock(step: 86_400))

        for id in ids {
            let one = try await first.participants(of: id)
            let two = try await later.participants(of: id)
            #expect(one.total != nil, "no total for \(id)")
            #expect(one.total == two.total, "total of \(id) changes between launches")
        }
    }

    @Test func theTotalDoesNotChangeBetweenTwoReads() async throws {
        let service = makeSocial(in: temporaryDirectory())

        let reads = try await (0..<5).asyncMap { _ in try await service.participants(of: "hellfest").total }

        #expect(Set(reads).count == 1)
    }

    @Test func festivalsDoNotAllShowTheSameTotal() async throws {
        let service = makeSocial(in: temporaryDirectory())
        var totals = Set<Int>()
        for id in try await demoFestivalIDs() {
            totals.insert(try #require(try await service.participants(of: id).total))
        }

        #expect(totals.count > 1)
    }

    @Test func theCountIsMarkedAsDemoData() async throws {
        let service = makeSocial(in: temporaryDirectory())

        #expect(try await service.participants(of: "hellfest").isDemo)
    }

    @Test func withoutAProfileNoNameIsReturnedWhateverTheFestival() async throws {
        let service = makeSocial(in: temporaryDirectory())
        try await service.setGoing(true, festival: "hellfest")

        for id in try await demoFestivalIDs() {
            #expect(try await service.participants(of: id).friends.isEmpty, "a name leaks for \(id)")
        }
    }

    @Test func signedInWithoutAProfileStillNoName() async throws {
        let directory = temporaryDirectory()
        let service = makeSocial(in: directory, auth: try await signedInAuth(in: directory))

        for id in try await demoFestivalIDs() {
            #expect(try await service.participants(of: id).friends.isEmpty, "a name leaks for \(id)")
        }
    }

    @Test func goingAddsMeToTheTotalAndNoLongerGoingTakesMeOut() async throws {
        let service = makeSocial(in: temporaryDirectory())
        let before = try #require(try await service.participants(of: "hellfest").total)

        try await service.setGoing(true, festival: "hellfest")
        let during = try #require(try await service.participants(of: "hellfest").total)
        try await service.setGoing(false, festival: "hellfest")
        let after = try #require(try await service.participants(of: "hellfest").total)

        #expect(during == before + 1)
        #expect(after == before)
    }

    @Test func goingTwiceCountsMeOnce() async throws {
        let service = makeSocial(in: temporaryDirectory())
        let before = try #require(try await service.participants(of: "hellfest").total)

        try await service.setGoing(true, festival: "hellfest")
        try await service.setGoing(true, festival: "hellfest")

        #expect(try await service.participants(of: "hellfest").total == before + 1)
    }

    @Test func goingToOneFestivalDoesNotChangeTheTotalOfAnother() async throws {
        let service = makeSocial(in: temporaryDirectory())
        let before = try await service.participants(of: "vieilles-charrues").total

        try await service.setGoing(true, festival: "hellfest")

        #expect(try await service.participants(of: "vieilles-charrues").total == before)
    }

    @Test func afterAResetIAmNoLongerCounted() async throws {
        let service = makeSocial(in: temporaryDirectory())
        let before = try await service.participants(of: "hellfest").total
        try await service.setGoing(true, festival: "hellfest")

        await service.reset()

        #expect(try await service.participants(of: "hellfest").total == before)
    }
}

extension Sequence {
    fileprivate func asyncMap<T>(_ transform: (Element) async throws -> T) async rethrows -> [T] {
        var result: [T] = []
        for element in self { result.append(try await transform(element)) }
        return result
    }
}
