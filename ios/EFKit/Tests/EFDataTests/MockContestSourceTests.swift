import Foundation
import Testing
import EFDomain
import EFData

// STORY-046 demo data: contests are attached to the demo partner festivals whose tier is `jeu-concours`
// (today only Les Vieilles Charrues). Assumed API (EFData, new file MockContestSource.swift + bundled contests.json):
//   struct MockContestSource: ContestSource { init() }
// Decisions: at least one demo contest is OPEN on 2026-12-11 (the UI flows need one) and ends before its festival
// starts; every contest has a prize title, an https prize visual, rules, a result day after its end day, and a
// premium bonus of 2 (the UX demo value); the contest ids are unique. The demo contest is
// `vieilles-charrues-pass` (the UI flows open it by that id).

private let paris: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    calendar.locale = Locale(identifier: "fr_FR")
    return calendar
}()

private let now = try! Date("2026-12-11T12:00:00+01:00", strategy: .iso8601)

@Suite struct MockContestSourceTests {
    private func contests() async throws -> [Contest] { try await MockContestSource().contests() }

    @Test func thereIsAtLeastOneOpenDemoContest() async throws {
        let open = ContestList.open(try await contests(), now: now, calendar: paris)
        #expect(!open.isEmpty)
    }

    @Test func theDemoPassContestExistsAndIsOpen() async throws {
        let demo = try #require(try await contests().first { $0.id == "vieilles-charrues-pass" })
        #expect(demo.isOpen(at: now, calendar: paris))
        #expect(demo.festivalId == "vieilles-charrues")
    }

    @Test func everyContestBelongsToAJeuConcoursPartnerFestival() async throws {
        let festivals = try await MockFestivalSource().festivals(updatedSince: nil)
        for contest in try await contests() {
            let festival = try #require(festivals.first { $0.id == contest.festivalId }, "\(contest.id): unknown festival")
            #expect(festival.partner?.tier == .jeuConcours, "\(contest.id) on \(festival.id)")
        }
    }

    @Test func everyContestIsComplete() async throws {
        for contest in try await contests() {
            #expect(!contest.prizeTitle.trimmingCharacters(in: .whitespaces).isEmpty, "\(contest.id) prize")
            #expect(!contest.rules.trimmingCharacters(in: .whitespaces).isEmpty, "\(contest.id) rules")
            #expect(contest.prizeImageURL?.scheme == "https", "\(contest.id) visual")
            #expect(contest.resultDate > contest.endDate, "\(contest.id) result after the end")
            #expect(contest.premiumExtraEntries == 2, "\(contest.id) demo bonus")
        }
    }

    @Test func aContestEndsBeforeItsFestivalStarts() async throws {
        let festivals = try await MockFestivalSource().festivals(updatedSince: nil)
        for contest in try await contests() {
            let start = try #require(festivals.first { $0.id == contest.festivalId }?.startDate, "\(contest.id)")
            #expect(contest.endDate < start, "\(contest.id)")
        }
    }

    @Test func theContestIdsAreUnique() async throws {
        let ids = try await contests().map(\.id)
        #expect(Set(ids).count == ids.count)
    }
}
