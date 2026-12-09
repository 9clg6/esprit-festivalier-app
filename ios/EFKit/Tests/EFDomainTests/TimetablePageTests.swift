import Foundation
import Testing
import EFDomain

// STORY-097 « Timetable : nouvelle mise en page » (E6; owner validated mockup B, tab « Timetable », on 2026-12-09).
// What B shows: day chips « Jeu Ven Sam Dim » (the chosen one filled), one star button « Seulement mes concerts »
// at the right of the chips, then one block per stage (name above, the sets in a white block): « 19:00–20:15 »,
// the artist's name, a star « Ajouter à ma timetable » (filled when picked). Caption « Horaires d'exemple. ».
// Assumed API (EFDomain, new file TimetablePage.swift; the SwiftUI view only draws what it says):
//   TimetablePage(detail: FestivalDetail, artists: [Artist], picks: Set<Performance.ID>, onlyMine: Bool,
//                 selectedDay: Date?, calendar: Calendar, now: Date)
//   .days: [TimetablePage.DayChip]     { date, label, accessibilityLabel, isSelected }
//   .stages: [TimetablePage.StageGroup]   { id: Stage.ID, name, slots: [Slot] }   of the selected day only
//   Slot { id: Performance.ID, artistId, artistName, timeText, isPicked, isNow, conflictNames: [String] }
//   .emptyText: String?                 shown instead of the stages when « Seulement mes concerts » leaves nothing
// Decisions specified here (open to the owner, listed in the report):
// - chip label: weekday short, capitalised, no dot, no number (« Jeu »); accessibilityLabel « jeudi 17 juin »;
// - selected day: `selectedDay` if it is one of the festival days, else the festival day of `now` if it is one,
//   else the first; exactly one chip is selected;
// - timeText: « 22:45–00:45 » (start–end, 24 h, en dash, the calendar's time zone);
// - stages in the festival's order, a stage with nothing to show is left out; sets by start;
// - `onlyMine` keeps the picked sets only; none left that day: no stage and
//   emptyText « Aucun concert coché ce jour-là. Touche ☆ pour en ajouter. » (today's sentence); otherwise nil;
// - artist unknown: « Artiste à confirmer » (today's behaviour);
// - kept from STORY-019 although B is silent: isNow (start <= now < end) and conflictNames (artists of the other
//   picked sets overlapping on another stage, by start; unknown artist: « un autre concert »).
// Left out: next set, artist photo in the rows, columns by stage (B is a vertical list).

private let paris: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    calendar.locale = Locale(identifier: "fr_FR")
    return calendar
}()

private func date(_ iso: String) -> Date { try! Date(iso, strategy: .iso8601) }

private let mainStage = Stage(id: "main", festivalId: "fest", name: "Mainstage 1")
private let templeStage = Stage(id: "temple", festivalId: "fest", name: "Temple")
private let clubStage = Stage(id: "club", festivalId: "fest", name: "Club")

private func set(_ id: String, on stage: Stage, _ start: String, _ end: String) -> Performance {
    Performance(
        id: id, festivalId: "fest", stageId: stage.id, artistId: id,
        start: date(start + ":00+02:00"), end: date(end + ":00+02:00"))
}

private let sets = [
    set("megadeth", on: mainStage, "2027-07-02T19:00", "2027-07-02T20:15"),
    set("iron-maiden", on: mainStage, "2027-07-02T22:45", "2027-07-03T00:45"),
    set("behemoth", on: templeStage, "2027-07-02T18:20", "2027-07-02T19:20"),
    set("unlisted", on: templeStage, "2027-07-02T20:30", "2027-07-02T21:30"),
    set("saturday-act", on: clubStage, "2027-07-03T21:00", "2027-07-03T22:00")
]

private let artists = ["megadeth": "Megadeth", "iron-maiden": "Iron Maiden", "behemoth": "Behemoth",
                       "saturday-act": "Saturday Act"].map { Artist(id: $0.key, name: $0.value) }

private func page(
    _ performances: [Performance] = sets, picks: Set<Performance.ID> = [], onlyMine: Bool = false,
    selectedDay: Date? = nil, now: String = "2027-06-01T12:00:00+02:00"
) -> TimetablePage {
    let festival = Festival(
        id: "fest", name: "Fest", city: "Rennes", latitude: 48.11, longitude: -1.68,
        startDate: date("2027-07-02T00:00:00+02:00"), endDate: date("2027-07-04T23:59:00+02:00"),
        website: URL(string: "https://example.org")!, description: "")
    return TimetablePage(
        detail: FestivalDetail(festival: festival, stages: [mainStage, templeStage, clubStage], performances: performances),
        artists: artists, picks: picks, onlyMine: onlyMine, selectedDay: selectedDay, calendar: paris, now: date(now))
}

private func ids(_ page: TimetablePage) -> [[Performance.ID]] { page.stages.map { $0.slots.map(\.id) } }

@Suite struct TimetablePageDaysTests {
    @Test func oneChipPerFestivalDayNamedByTheShortWeekday() {
        let days = page().days

        #expect(days.map(\.label) == ["Ven", "Sam"])
        #expect(days.map(\.accessibilityLabel) == ["vendredi 2 juillet", "samedi 3 juillet"])
        #expect(days.map(\.date) == [date("2027-07-02T00:00:00+02:00"), date("2027-07-03T00:00:00+02:00")])
    }

    @Test func noPerformanceGivesNoChipAndNoStage() {
        let empty = page([])

        #expect(empty.days.isEmpty)
        #expect(empty.stages.isEmpty)
    }

    @Test func theFirstDayIsSelectedBeforeTheFestival() {
        #expect(page().days.map(\.isSelected) == [true, false])
    }

    @Test func theDayPlayingNowIsSelected() {
        let during = page(now: "2027-07-03T22:30:00+02:00")

        #expect(during.days.map(\.isSelected) == [false, true])
        #expect(ids(during) == [["saturday-act"]])
    }

    @Test func theLateNightStillBelongsToTheDayBefore() {
        #expect(page(now: "2027-07-03T01:00:00+02:00").days.map(\.isSelected) == [true, false])
    }

    @Test func theChosenDayWinsOverNow() {
        let chosen = page(selectedDay: date("2027-07-03T00:00:00+02:00"), now: "2027-07-02T20:00:00+02:00")

        #expect(chosen.days.map(\.isSelected) == [false, true])
    }

    @Test func aChosenDayThatIsNotAFestivalDayFallsBackToTheFirst() {
        #expect(page(selectedDay: date("2027-08-01T00:00:00+02:00")).days.map(\.isSelected) == [true, false])
    }
}

@Suite struct TimetablePageStagesTests {
    @Test func theSelectedDayListsItsStagesInFestivalOrderAndSetsByStart() {
        let friday = page()

        #expect(friday.stages.map(\.name) == ["Mainstage 1", "Temple"])
        #expect(ids(friday) == [["megadeth", "iron-maiden"], ["behemoth", "unlisted"]])
    }

    @Test func aStageWithNothingThatDayIsLeftOut() {
        let saturday = page(selectedDay: date("2027-07-03T00:00:00+02:00"))

        #expect(saturday.stages.map(\.name) == ["Club"])
    }

    @Test func aSlotReadsStartDashEndInTheCalendarsTimeZone() {
        let slots = page().stages.flatMap(\.slots)

        #expect(slots.first { $0.id == "megadeth" }?.timeText == "19:00–20:15")
        #expect(slots.first { $0.id == "iron-maiden" }?.timeText == "22:45–00:45")
    }

    @Test func aSlotNamesItsArtistOrAdmitsItDoesNotKnow() {
        let slots = page().stages.flatMap(\.slots)

        #expect(slots.first { $0.id == "megadeth" }?.artistName == "Megadeth")
        #expect(slots.first { $0.id == "megadeth" }?.artistId == "megadeth")
        #expect(slots.first { $0.id == "unlisted" }?.artistName == "Artiste à confirmer")
    }
}

@Suite struct TimetablePagePicksTests {
    @Test func aPickedSetIsMarkedPicked() {
        let slots = page(picks: ["iron-maiden"]).stages.flatMap(\.slots)

        #expect(slots.filter(\.isPicked).map(\.id) == ["iron-maiden"])
    }

    @Test func seulementMesConcertsKeepsThePickedSetsOfTheDay() {
        let mine = page(picks: ["iron-maiden", "behemoth", "saturday-act"], onlyMine: true)

        #expect(ids(mine) == [["iron-maiden"], ["behemoth"]])
        #expect(mine.emptyText == nil)
    }

    @Test func seulementMesConcertsLeavesOutAStageWithoutPickedSet() {
        #expect(page(picks: ["behemoth"], onlyMine: true).stages.map(\.name) == ["Temple"])
    }

    @Test func seulementMesConcertsWithNothingPickedThatDayExplainsHowToAddOne() {
        let mine = page(picks: ["saturday-act"], onlyMine: true)

        #expect(mine.stages.isEmpty)
        #expect(mine.emptyText == "Aucun concert coché ce jour-là. Touche ☆ pour en ajouter.")
    }

    @Test func withoutTheFilterThereIsNoEmptyText() {
        #expect(page().emptyText == nil)
    }

    @Test func theFilterDoesNotHideTheDayChips() {
        #expect(page(onlyMine: true).days.count == 2)
    }
}

@Suite struct TimetablePageNowAndConflictTests {
    @Test func theSetPlayingNowIsMarkedFromItsStartUntilItsEnd() {
        func now(_ at: String) -> [Performance.ID] {
            page(now: at).stages.flatMap(\.slots).filter(\.isNow).map(\.id)
        }

        #expect(Set(now("2027-07-02T19:00:00+02:00")) == ["megadeth", "behemoth"])
        #expect(now("2027-07-02T20:15:00+02:00").isEmpty)
        #expect(now("2027-07-02T18:59:00+02:00") == ["behemoth"])
    }

    @Test func twoPickedSetsOverlappingOnTwoStagesNameEachOther() {
        let slots = page(picks: ["megadeth", "behemoth"]).stages.flatMap(\.slots)

        #expect(slots.first { $0.id == "megadeth" }?.conflictNames == ["Behemoth"])
        #expect(slots.first { $0.id == "behemoth" }?.conflictNames == ["Megadeth"])
        #expect(slots.first { $0.id == "iron-maiden" }?.conflictNames == [])
    }

    @Test func aConflictWithAnUnknownArtistSaysAnotherConcert() {
        // `ghost` has no artist in `artists`; it overlaps megadeth (19:00–20:15) on another stage.
        let ghost = set("ghost", on: clubStage, "2027-07-02T19:30", "2027-07-02T20:00")
        let slots = page(sets + [ghost], picks: ["megadeth", "ghost"]).stages.flatMap(\.slots)

        #expect(slots.first { $0.id == "megadeth" }?.conflictNames == ["un autre concert"])
    }

    @Test func aSetThatIsNotPickedHasNoConflict() {
        let slots = page(picks: ["megadeth"]).stages.flatMap(\.slots)

        #expect(slots.allSatisfy { $0.conflictNames.isEmpty })
    }
}
