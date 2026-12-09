import Foundation
import Testing
import EFDomain
import EFData

// STORY-097 on the demo data: the UI tests (TimetableFlowTests) rely on Hellfest's four days. Uses `TimetablePage`.

private let paris: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    calendar.locale = Locale(identifier: "fr_FR")
    return calendar
}()

@Suite struct MockTimetablePageTests {
    private func hellfest(selectedDay: Date? = nil) async throws -> TimetablePage {
        let festivals = MockFestivalSource()
        let detail = try await festivals.festival(id: "hellfest")
        let artists = try await MockArtistSource().artists(ids: detail.performances.map(\.artistId))
        return TimetablePage(
            detail: detail, artists: artists, picks: [], onlyMine: false,
            selectedDay: selectedDay, calendar: paris, now: try Date("2026-12-09T12:00:00+01:00", strategy: .iso8601))
    }

    @Test func hellfestHasFourDayChipsThuToSun() async throws {
        #expect(try await hellfest().days.map(\.label) == ["Jeu", "Ven", "Sam", "Dim"])
    }

    @Test func hellfestThursdayIsOneSetOnEachStage() async throws {
        let thursday = try await hellfest()

        #expect(thursday.stages.map(\.name) == ["Mainstage 1", "Mainstage 2", "Temple"])
        #expect(thursday.stages.map { $0.slots.map(\.artistName) } == [["Bring Me the Horizon"], ["Alice Cooper"], ["Limp Bizkit"]])
        #expect(thursday.stages[1].slots.first?.timeText == "20:00–21:15")
    }
}
