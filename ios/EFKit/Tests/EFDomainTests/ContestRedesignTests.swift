import Foundation
import Testing
import EFDomain

// Contest redesign (Clément, TestFlight 2026-12-11: « la card de concours doit avoir une place prédominante, l'écran
// du concours doit être plus riche »). Domain part: the countdown on the hero card / contest header, and the richer
// contest content. Assumed API (EFDomain, Contest.swift):
//   func countdownText(now: Date, calendar: Calendar) -> String?
//        « Plus que 12 jours » / « Plus que 1 jour » / « Dernier jour » (the end day itself, until its last minute);
//        nil once the contest is over. Whole Paris days between today and the END DAY (not 24 h blocks).
//   new stored fields, appended to init with defaults: prizeDetails: String = "", gains: [String] = []
//        init(…, premiumExtraEntries:, prizeDetails:, gains:)
//        prizeDetails: a paragraph describing the prize; gains: « Ce que tu gagnes », one short line per item.

private func iso(_ text: String) -> Date { try! Date(text, strategy: .iso8601) }

private let paris: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    calendar.locale = Locale(identifier: "fr_FR")
    return calendar
}()

private func contest(ends end: String = "2027-06-30T00:00:00+02:00") -> Contest {
    Contest(
        id: "c1", festivalId: "vieilles-charrues", prizeTitle: "2 pass 3 jours",
        prizeImageURL: URL(string: "https://example.org/pass.jpg"), endDate: iso(end),
        resultDate: iso("2027-07-02T12:00:00+02:00"), rules: "Règlement.", premiumExtraEntries: 2,
        prizeDetails: "Deux pass pour les trois jours, camping inclus.", gains: ["2 pass 3 jours", "Camping"])
}

@Suite struct ContestCountdownTests {
    @Test func manyDaysBeforeTheEndTheCountdownCountsTheDays() {
        // June 18th to June 30th: 12 days.
        let text = contest().countdownText(now: iso("2027-06-18T09:00:00+02:00"), calendar: paris)
        #expect(text == "Plus que 12 jours")
    }

    @Test func theDayBeforeTheEndDayItIsOneDay() {
        let text = contest().countdownText(now: iso("2027-06-29T23:30:00+02:00"), calendar: paris)
        #expect(text == "Plus que 1 jour")
    }

    @Test func onTheEndDayItIsTheLastDay() {
        #expect(contest().countdownText(now: iso("2027-06-30T00:05:00+02:00"), calendar: paris) == "Dernier jour")
        #expect(contest().countdownText(now: iso("2027-06-30T23:30:00+02:00"), calendar: paris) == "Dernier jour")
    }

    @Test func daysAreParisDaysNotBlocksOf24Hours() {
        // 22:30 UTC on June 28th is 00:30 on June 29th in Paris: one day left, not two.
        let text = contest().countdownText(now: iso("2027-06-28T22:30:00Z"), calendar: paris)
        #expect(text == "Plus que 1 jour")
    }

    @Test func aDaylightSavingChangeDoesNotShiftTheCount() {
        // Clocks go back on 2027-10-31 in Paris (a 25 h day): Oct 29th to Nov 2nd is 4 days.
        let text = contest(ends: "2027-11-02T00:00:00+01:00")
            .countdownText(now: iso("2027-10-29T08:00:00+02:00"), calendar: paris)
        #expect(text == "Plus que 4 jours")
    }

    @Test func anEndedContestHasNoCountdown() {
        #expect(contest().countdownText(now: iso("2027-07-01T00:00:00+02:00"), calendar: paris) == nil)
        #expect(contest().countdownText(now: iso("2027-08-01T12:00:00+02:00"), calendar: paris) == nil)
    }
}

@Suite struct ContestRichContentTests {
    @Test func aContestKeepsItsPrizeDetailsAndGains() {
        let c = contest()
        #expect(c.prizeDetails == "Deux pass pour les trois jours, camping inclus.")
        #expect(c.gains == ["2 pass 3 jours", "Camping"])
    }

    @Test func aContestBuiltWithoutThemHasNoDetailsAndNoGains() {
        let c = Contest(
            id: "c2", festivalId: "f", prizeTitle: "Un pass", prizeImageURL: nil, endDate: iso("2027-06-30T00:00:00+02:00"),
            resultDate: iso("2027-07-02T12:00:00+02:00"), rules: "R", premiumExtraEntries: 0)
        #expect(c.prizeDetails.isEmpty)
        #expect(c.gains.isEmpty)
    }

    @Test func theNewFieldsSurviveEncodingAndDecoding() throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let back = try decoder.decode(Contest.self, from: encoder.encode(contest()))
        #expect(back == contest())
    }
}
