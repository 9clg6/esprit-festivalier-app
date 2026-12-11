import Foundation
import Testing
import EFDomain
@testable import EFData

// Contest redesign, data part. The bundled contests.json carries the new fields: `prizeDetails` (a paragraph) and
// `gains` (array of short lines, « Ce que tu gagnes »). The prize image of a demo contest is the image of its festival.
// A contest JSON WITHOUT the new fields still decodes (older snapshots, a future server): empty details, no gains.

private let paris: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    return calendar
}()

@Suite struct ContestRedesignDataTests {
    private func contests() async throws -> [Contest] { try await MockContestSource().contests() }

    @Test func everyDemoContestDescribesItsPrize() async throws {
        for contest in try await contests() {
            #expect(!contest.prizeDetails.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(contest.id) details")
        }
    }

    @Test func everyDemoContestListsAtLeastTwoGainsWithText() async throws {
        for contest in try await contests() {
            #expect(contest.gains.count >= 2, "\(contest.id) gains")
            #expect(contest.gains.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty }, "\(contest.id)")
        }
    }

    @Test func theDemoPrizeImageIsTheFestivalsImage() async throws {
        let festivals = try await MockFestivalSource().festivals(updatedSince: nil)
        for contest in try await contests() {
            let festival = try #require(festivals.first { $0.id == contest.festivalId })
            #expect(contest.prizeImageURL == festival.imageURL, "\(contest.id)")
        }
    }

    @Test func theDemoContestHasACountdownTextOnItsOpenDays() async throws {
        let demo = try #require(try await contests().first { $0.id == "vieilles-charrues-pass" })
        let now = try Date("2026-12-11T12:00:00+01:00", strategy: .iso8601)
        let text = try #require(demo.countdownText(now: now, calendar: paris))
        #expect(text.hasPrefix("Plus que "))
    }

    @Test func aContestJSONWithoutTheNewFieldsStillDecodes() throws {
        let json = """
        {"id":"old","festivalId":"f","prizeTitle":"Un pass","prizeImageURL":null,
         "endDate":"2027-06-30T00:00:00+02:00","resultDate":"2027-07-02T12:00:00+02:00",
         "rules":"R","premiumExtraEntries":0}
        """
        let contest = try catalogDecoder.decode(Contest.self, from: Data(json.utf8))
        #expect(contest.prizeDetails.isEmpty)
        #expect(contest.gains.isEmpty)
    }
}
