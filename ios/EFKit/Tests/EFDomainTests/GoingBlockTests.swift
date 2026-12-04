import Foundation
import Testing
import EFDomain

// STORY-071, E5 block "Qui y va", reduced to the button and the total (friends and "Inviter" come with
// STORY-073/075). Need: PRD FR-037 ("Pas de bouton sur un festival terminé"), FR-043 ("Total nul : rien ne
// s'affiche, jamais « 0 y vont ». Au-delà de 999 : « 1,2 k »"), UX E5 "Bloc Qui y va".
// Assumed API (EFDomain, pure):
//   public struct GoingBlock: Sendable, Equatable {
//     public let isGoing: Bool          // the button's state
//     public let totalText: String?     // nil: nothing to show under the button
//     public init?(festival: Festival, isGoing: Bool, participants: Participants?, now: Date)
//     // init? returns nil (no block at all) once the festival has ended (endDate < now)
//   }
// Total text (UX): "128 y vont"; one person: "1 personne y va"; me alone: "Tu y vas"; above 999 "1,2 k y vont".
// Open question (PRD silent): no counter yet (total nil) while I go shows "Tu y vas" (my own state only).

private func date(_ iso: String) -> Date { try! Date(iso, strategy: .iso8601) }

private let festival = Festival(
    id: "hellfest", name: "Hellfest", city: "Clisson", latitude: 47.09, longitude: -1.28,
    startDate: date("2026-12-10T10:00:00+01:00"), endDate: date("2026-12-12T23:00:00+01:00"),
    website: URL(string: "https://example.org")!, description: ""
)

private func block(
    going: Bool = false, total: Int?, now: String = "2026-12-04T12:00:00+01:00"
) -> GoingBlock? {
    GoingBlock(
        festival: festival, isGoing: going,
        participants: Participants(friends: [], total: total, isDemo: true), now: date(now))
}

@Suite struct GoingBlockTests {
    @Test func anUpcomingFestivalHasABlockWhoseButtonFollowsMyState() throws {
        #expect(try #require(block(going: false, total: 5)).isGoing == false)
        #expect(try #require(block(going: true, total: 5)).isGoing)
    }

    @Test func aFestivalInProgressHasABlock() {
        #expect(block(total: 5, now: "2026-12-11T12:00:00+01:00") != nil)
    }

    @Test func anEndedFestivalHasNoBlock() {
        #expect(block(total: 128, now: "2026-12-13T00:00:00+01:00") == nil)
    }

    @Test func aFestivalEndingExactlyNowIsNotEnded() {
        #expect(block(total: 5, now: "2026-12-12T23:00:00+01:00") != nil)
    }

    @Test func theTotalIsShownAsTheNumberWhoGo() throws {
        #expect(try #require(block(total: 128)).totalText == "128 y vont")
        #expect(try #require(block(total: 2)).totalText == "2 y vont")
        #expect(try #require(block(total: 999)).totalText == "999 y vont")
    }

    @Test func aSingleOtherPersonIsWrittenInTheSingular() throws {
        #expect(try #require(block(total: 1)).totalText == "1 personne y va")
    }

    @Test func iAloneAmTold() throws {
        #expect(try #require(block(going: true, total: 1)).totalText == "Tu y vas")
    }

    @Test func aTotalOfZeroNeverShowsZero() throws {
        let zero = try #require(block(total: 0))
        #expect(zero.totalText == nil)
        #expect(try #require(block(going: true, total: 0)).totalText?.contains("0") != true)
    }

    @Test func noCounterYetShowsNoTotalWhenIDoNotGo() throws {
        #expect(try #require(block(going: false, total: nil)).totalText == nil)
    }

    @Test func noCounterYetShowsOnlyMyOwnState() throws {
        #expect(try #require(block(going: true, total: nil)).totalText == "Tu y vas")
    }

    @Test func noParticipantsReadYetShowsTheButtonAlone() throws {
        let alone = try #require(
            GoingBlock(festival: festival, isGoing: false, participants: nil, now: date("2026-12-04T12:00:00+01:00")))
        #expect(alone.totalText == nil)
    }

    @Test func aTotalAboveNineHundredNinetyNineIsShortened() throws {
        #expect(try #require(block(total: 1234)).totalText == "1,2 k y vont")
        #expect(try #require(block(total: 12_000)).totalText == "12 k y vont")
    }
}
