import Foundation
import Testing
import EFDomain

// STORY-046 « Jeux concours » in demo mode (FR-022, FR-007, UX Phase 2 « Concours »). No server, no draw (STORY-047).
// Need: a contest has a prize (visual + title), a festival, an end date, a result date and rules (règlement). It is
// open until the END OF ITS END DAY on the Paris calendar. « Participer » needs an account; one free participation per
// account; a premium account has extra entries, a number set PER CONTEST (UX demo value: « +2 entrées »); nothing is
// ever paid. After participating the screen says « Tu participes · résultat le 2 juin ».
// Assumed API (EFDomain, new file Contest.swift):
//   struct Contest: Sendable, Codable, Hashable, Identifiable
//        init(id:festivalId:prizeTitle:prizeImageURL:endDate:resultDate:rules:premiumExtraEntries:)
//        id, festivalId: Festival.ID, prizeTitle, prizeImageURL: URL?, endDate, resultDate, rules: String,
//        premiumExtraEntries: Int
//        func isOpen(at now: Date, calendar: Calendar) -> Bool
//        func entries(isPremium: Bool) -> Int                       free = 1, premium = 1 + premiumExtraEntries
//        var premiumBonusText: String?                              « +2 entrées », « +1 entrée », nil for 0
//        func participationText(calendar: Calendar) -> String        « Tu participes · résultat le 2 juin »
//   struct ContestParticipation: Sendable, Codable, Hashable
//        init(contestId:accountId:entries:festivalOptIn:createdAt:)  (same labels as properties)
//   enum ContestAction: Sendable, Equatable { case signInToParticipate, participate, participating, ended }
//   Contest.action(session: AuthSession?, participation: ContestParticipation?, now: Date, calendar: Calendar)
//        -> ContestAction
//   enum ContestList { static func open(_ contests: [Contest], now: Date, calendar: Calendar) -> [Contest] }
//   protocol ContestSource: Sendable { func contests() async throws -> [Contest] }

private func iso(_ text: String) -> Date { try! Date(text, strategy: .iso8601) }

private let paris: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    calendar.locale = Locale(identifier: "fr_FR")
    return calendar
}()

private func contest(
    _ id: String = "c1", ends end: String = "2027-06-01T00:00:00+02:00", result: String = "2027-06-02T12:00:00+02:00",
    extra: Int = 2
) -> Contest {
    Contest(
        id: id, festivalId: "vieilles-charrues", prizeTitle: "2 pass 4 jours", prizeImageURL: URL(string: "https://example.org/pass.jpg"),
        endDate: iso(end), resultDate: iso(result), rules: "Un tirage au sort parmi les participants.", premiumExtraEntries: extra)
}

private let account = AuthSession(userId: "u1", provider: .apple, email: nil, createdAt: iso("2026-12-01T10:00:00+01:00"))

private func joined(_ contest: Contest) -> ContestParticipation {
    ContestParticipation(
        contestId: contest.id, accountId: "u1", entries: 1, festivalOptIn: false, createdAt: iso("2026-12-11T10:00:00+01:00"))
}

@Suite struct ContestOpeningTests {
    @Test func aContestIsOpenBeforeItsEndDay() {
        #expect(contest().isOpen(at: iso("2027-05-20T12:00:00+02:00"), calendar: paris))
    }

    @Test func aContestIsStillOpenLateOnItsEndDay() {
        #expect(contest().isOpen(at: iso("2027-06-01T23:30:00+02:00"), calendar: paris))
    }

    @Test func aContestIsClosedFromTheDayAfterItsEndDay() {
        #expect(!contest().isOpen(at: iso("2027-06-02T00:00:00+02:00"), calendar: paris))
    }

    @Test func theEndDayIsReadOnTheParisCalendarNotUTC() {
        // 22:30 UTC on June 1st is 00:30 on June 2nd in Paris: closed.
        #expect(!contest().isOpen(at: iso("2027-06-01T22:30:00Z"), calendar: paris))
    }
}

@Suite struct ContestEntriesTests {
    @Test func aFreeAccountHasOneEntry() {
        #expect(contest().entries(isPremium: false) == 1)
    }

    @Test func aPremiumAccountHasTheContestsExtraEntriesOnTop() {
        #expect(contest(extra: 2).entries(isPremium: true) == 3)
        #expect(contest(extra: 5).entries(isPremium: true) == 6)
    }

    @Test func aContestWithoutExtraEntriesGivesPremiumOneEntry() {
        #expect(contest(extra: 0).entries(isPremium: true) == 1)
    }

    @Test func thePremiumBonusIsTheContestsOwnNumber() {
        #expect(contest(extra: 2).premiumBonusText == "+2 entrées")
        #expect(contest(extra: 5).premiumBonusText == "+5 entrées")
        #expect(contest(extra: 1).premiumBonusText == "+1 entrée")
    }

    @Test func noBonusTextWithoutExtraEntries() {
        #expect(contest(extra: 0).premiumBonusText == nil)
    }
}

@Suite struct ContestActionTests {
    private let now = iso("2026-12-11T12:00:00+01:00")

    @Test func signedOutTheActionIsToSignIn() {
        let action = contest().action(session: nil, participation: nil, now: now, calendar: paris)
        #expect(action == .signInToParticipate)
    }

    @Test func signedInTheActionIsToParticipate() {
        let action = contest().action(session: account, participation: nil, now: now, calendar: paris)
        #expect(action == .participate)
    }

    @Test func afterParticipatingTheActionIsGone() {
        let c = contest()
        let action = c.action(session: account, participation: joined(c), now: now, calendar: paris)
        #expect(action == .participating)
    }

    @Test func anEndedContestAllowsNoParticipation() {
        let late = iso("2027-06-03T12:00:00+02:00")
        #expect(contest().action(session: account, participation: nil, now: late, calendar: paris) == .ended)
    }

    @Test func anEndedContestDoesNotAskSignedOutPeopleToSignIn() {
        let late = iso("2027-06-03T12:00:00+02:00")
        #expect(contest().action(session: nil, participation: nil, now: late, calendar: paris) == .ended)
    }

    @Test func theParticipationTextNamesTheResultDay() {
        let text = contest(result: "2027-06-02T12:00:00+02:00").participationText(calendar: paris)
        #expect(text == "Tu participes · résultat le 2 juin")
    }

    @Test func theResultDayIsReadOnTheParisCalendar() {
        // 23:30 UTC on June 1st is already June 2nd in Paris.
        let text = contest(result: "2027-06-01T23:30:00Z").participationText(calendar: paris)
        #expect(text == "Tu participes · résultat le 2 juin")
    }
}

@Suite struct ContestListTests {
    private let now = iso("2026-12-11T12:00:00+01:00")

    @Test func theListKeepsOpenContestsEndingSoonestFirst() {
        let later = contest("later", ends: "2027-06-20T00:00:00+02:00")
        let sooner = contest("sooner", ends: "2027-06-01T00:00:00+02:00")
        let over = contest("over", ends: "2026-11-01T00:00:00+01:00")

        let ids = ContestList.open([later, over, sooner], now: now, calendar: paris).map(\.id)

        #expect(ids == ["sooner", "later"])
    }

    @Test func noOpenContestGivesAnEmptyList() {
        let over = contest("over", ends: "2026-11-01T00:00:00+01:00")
        #expect(ContestList.open([over], now: now, calendar: paris).isEmpty)
        #expect(ContestList.open([], now: now, calendar: paris).isEmpty)
    }
}
