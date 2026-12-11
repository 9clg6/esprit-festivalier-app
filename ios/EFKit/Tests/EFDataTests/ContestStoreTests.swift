import Foundation
import Testing
import EFDomain
import EFData

// STORY-046: participations are kept on the device in `contests.json` (like favorites, ADR-004; demo mode, no server).
// Helpers `temporaryDirectory`, `SteppingClock` in FavoritesStoreTests.swift.
// Assumed API (EFData, new file ContestStore.swift):
//   actor ContestStore
//        init(directory: URL, now: @escaping @Sendable () -> Date, calendar: Calendar)
//        var participations: [ContestParticipation]
//        func participation(contestId: Contest.ID, accountId: String) -> ContestParticipation?
//        @discardableResult func participate(in contest: Contest, as session: AuthSession, isPremium: Bool,
//                                            festivalOptIn: Bool) throws -> ContestParticipation
//        func reload()                         re-reads the file (the account deletion erases the folder)
//   enum ContestError: Error, Equatable { case closed, alreadyParticipating }
// Decisions: one participation per (contest, account); a second one throws `alreadyParticipating` and changes
// nothing; a closed contest (store clock, Paris calendar) throws `closed` and stores nothing; `entries` is
// `contest.entries(isPremium:)`; the opt-in is stored as given and is independent of the participation;
// `createdAt` is the store clock; an unreadable file reads as empty (kept aside as `contests.corrupt.json`).

private func iso(_ text: String) -> Date { try! Date(text, strategy: .iso8601) }

private let paris: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    calendar.locale = Locale(identifier: "fr_FR")
    return calendar
}()

private func contest(_ id: String = "c1", ends end: String = "2027-06-01T00:00:00+02:00", extra: Int = 2) -> Contest {
    Contest(
        id: id, festivalId: "vieilles-charrues", prizeTitle: "2 pass", prizeImageURL: nil, endDate: iso(end),
        resultDate: iso("2027-06-02T12:00:00+02:00"), rules: "Règlement.", premiumExtraEntries: extra)
}

private func session(_ id: String) -> AuthSession {
    AuthSession(userId: id, provider: .apple, email: nil, createdAt: iso("2026-12-01T10:00:00+01:00"))
}

private func store(in directory: URL, now: String = "2026-12-11T12:00:00+01:00") -> ContestStore {
    ContestStore(directory: directory, now: { iso(now) }, calendar: paris)
}

@Suite struct ContestStoreTests {
    @Test func aNewStoreHasNoParticipation() async {
        let contests = store(in: temporaryDirectory())
        #expect(await contests.participations.isEmpty)
        #expect(await contests.participation(contestId: "c1", accountId: "u1") == nil)
    }

    @Test func participatingIsRemembered() async throws {
        let contests = store(in: temporaryDirectory())

        let made = try await contests.participate(in: contest(), as: session("u1"), isPremium: false, festivalOptIn: false)

        #expect(made.contestId == "c1")
        #expect(made.accountId == "u1")
        #expect(made.entries == 1)
        #expect(made.createdAt == iso("2026-12-11T12:00:00+01:00"))
        #expect(await contests.participation(contestId: "c1", accountId: "u1") == made)
    }

    @Test func aPremiumAccountGetsItsExtraEntries() async throws {
        let contests = store(in: temporaryDirectory())

        let made = try await contests.participate(in: contest(extra: 2), as: session("u1"), isPremium: true, festivalOptIn: false)

        #expect(made.entries == 3)
    }

    @Test func theCommunicationsOptInIsStoredAsGivenAndIsNotRequired() async throws {
        let contests = store(in: temporaryDirectory())

        let without = try await contests.participate(in: contest("a"), as: session("u1"), isPremium: false, festivalOptIn: false)
        let with = try await contests.participate(in: contest("b"), as: session("u1"), isPremium: false, festivalOptIn: true)

        #expect(without.festivalOptIn == false)
        #expect(with.festivalOptIn == true)
    }

    @Test func anAccountParticipatesOnlyOncePerContest() async throws {
        let contests = store(in: temporaryDirectory())
        let first = try await contests.participate(in: contest(), as: session("u1"), isPremium: false, festivalOptIn: false)

        await #expect(throws: ContestError.alreadyParticipating) {
            try await contests.participate(in: contest(), as: session("u1"), isPremium: true, festivalOptIn: true)
        }

        #expect(await contests.participations == [first], "the first participation is kept unchanged")
    }

    @Test func anotherAccountCanParticipateInTheSameContest() async throws {
        let contests = store(in: temporaryDirectory())
        try await contests.participate(in: contest(), as: session("u1"), isPremium: false, festivalOptIn: false)

        try await contests.participate(in: contest(), as: session("u2"), isPremium: false, festivalOptIn: false)

        #expect(await contests.participation(contestId: "c1", accountId: "u2") != nil)
        #expect(await contests.participations.count == 2)
    }

    @Test func theSameAccountCanParticipateInAnotherContest() async throws {
        let contests = store(in: temporaryDirectory())
        try await contests.participate(in: contest("a"), as: session("u1"), isPremium: false, festivalOptIn: false)

        try await contests.participate(in: contest("b"), as: session("u1"), isPremium: false, festivalOptIn: false)

        #expect(await contests.participations.count == 2)
    }

    @Test func anotherAccountDoesNotSeeMyParticipation() async throws {
        let contests = store(in: temporaryDirectory())
        try await contests.participate(in: contest(), as: session("u1"), isPremium: false, festivalOptIn: false)

        #expect(await contests.participation(contestId: "c1", accountId: "u2") == nil)
    }

    @Test func aClosedContestRefusesAndStoresNothing() async {
        let contests = store(in: temporaryDirectory(), now: "2027-06-02T00:00:00+02:00")

        await #expect(throws: ContestError.closed) {
            try await contests.participate(in: contest(), as: session("u1"), isPremium: false, festivalOptIn: false)
        }

        #expect(await contests.participations.isEmpty)
    }

    @Test func theLastDayIsStillOpen() async throws {
        let contests = store(in: temporaryDirectory(), now: "2027-06-01T23:30:00+02:00")

        try await contests.participate(in: contest(), as: session("u1"), isPremium: false, festivalOptIn: false)

        #expect(await contests.participations.count == 1)
    }

    @Test func participationsSurviveARelaunch() async throws {
        let directory = temporaryDirectory()
        let made = try await store(in: directory)
            .participate(in: contest(), as: session("u1"), isPremium: true, festivalOptIn: true)

        let relaunched = store(in: directory)

        #expect(await relaunched.participation(contestId: "c1", accountId: "u1") == made)
        await #expect(throws: ContestError.alreadyParticipating) {
            try await relaunched.participate(in: contest(), as: session("u1"), isPremium: false, festivalOptIn: false)
        }
    }

    @Test func reloadAfterTheFolderIsErasedGivesAnEmptyStore() async throws {
        let directory = temporaryDirectory()
        let contests = store(in: directory)
        try await contests.participate(in: contest(), as: session("u1"), isPremium: false, festivalOptIn: false)

        try FileManager.default.removeItem(at: directory)
        await contests.reload()

        #expect(await contests.participations.isEmpty)
    }

    @Test func anUnreadableFileGivesAnEmptyStoreAndIsKeptAside() async throws {
        let directory = temporaryDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: directory.appending(path: "contests.json"))
        let contests = store(in: directory)
        #expect(await contests.participations.isEmpty)

        try await contests.participate(in: contest(), as: session("u1"), isPremium: false, festivalOptIn: false)

        let kept = try Data(contentsOf: directory.appending(path: "contests.corrupt.json"))
        #expect(try #require(String(data: kept, encoding: .utf8)) == "not json")
    }
}
