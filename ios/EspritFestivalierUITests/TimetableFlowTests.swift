import XCTest

/// STORY-097 « Timetable : nouvelle mise en page » (E6; mockup B validated on 2026-12-09: day chips, one star filter,
/// one block per stage, rows « 19:00–20:15 · artiste · ☆ »). Local only, like FestivalSheetFlowTests.
/// Launch (DEBUG, mock data): `-resetDemoState YES -hasSeenWelcome YES -initialTab home -notificationStatus denied
/// -openURL espritfestivalier://festival/hellfest`, then « Tout voir › » (`festival.timetable.seeAll`).
/// Hellfest demo data: Thu 17 June: Bring Me the Horizon 18:00–19:15 (Mainstage 1), Alice Cooper 20:00–21:15
/// (Mainstage 2), Limp Bizkit 22:00–23:15 (Temple); Fri 18: Iron Maiden (MS2), Anthrax (Temple), Mastodon (MS1).
/// Accessibility identifiers the view must set (`<perf>` is the performance id, e.g. `hellfest-alice-cooper`,
/// `<stage>` the stage id, e.g. `hellfest-temple`, `<n>` the chip's index from 0):
///   `timetable.day.<n>`        a day chip (labels « Jeu », « Ven », « Sam », « Dim »; `isSelected` on the chosen one)
///   `timetable.onlyMine`       the one star button « Seulement mes concerts » (in the page, not in the navigation
///                              bar; `isSelected` while the filter is on)
///   `timetable.stage.<stage>`  the stage name above its block (label = the name, e.g. « Temple »)
///   `timetable.slot.<perf>`    the row, opens the artist page; label « Alice Cooper, 20:00–21:15 » (name, then time)
///   `timetable.pick.<perf>`    the star of the row, its own 44 pt button: « Ajouter à ma timetable » /
///                              « Retirer de ma timetable » (`isSelected` when picked); not inside the row's link
///   `timetable.now.<perf>`     « Maintenant » marker on a set playing now (kept from STORY-019; B does not show it)
///   `timetable.empty`          the sentence shown when the filter leaves nothing that day
///   `timetable.demoCaption`    « Horaires d'exemple » caption (demo data), honest about invented times
@MainActor
final class TimetableFlowTests: XCTestCase {
    private var app: XCUIApplication!

    // No setUp override: see FestivalsMapFlowTests (Swift 6.1 isolation).
    private func openTimetable(extra: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-resetDemoState", "YES", "-hasSeenWelcome", "YES", "-initialTab", "home", "-notificationStatus", "denied",
            "-openURL", "espritfestivalier://festival/hellfest"
        ] + extra
        app.launch()
        let seeAll = element("festival.timetable.seeAll")
        XCTAssertTrue(seeAll.waitForExistence(timeout: uiWait), "E5 leads to the timetable")
        for _ in 0..<5 where !seeAll.isHittable { app.swipeUp() }
        seeAll.tap()
        XCTAssertTrue(element("timetable.day.0").waitForExistence(timeout: uiWait), "the timetable opens")
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func gone(_ element: XCUIElement, timeout: TimeInterval = uiWait) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    func testTheTimetableIsDayChipsOneStarFilterAndOneBlockPerStage() {
        openTimetable()

        let chips = (0..<4).map { element("timetable.day.\($0)") }
        XCTAssertEqual(chips.map(\.label), ["Jeu", "Ven", "Sam", "Dim"])
        XCTAssertTrue(chips[0].isSelected, "before the festival the first day is chosen")
        XCTAssertFalse(chips[1].isSelected)
        let window = app.windows.firstMatch.frame
        for chip in chips {
            XCTAssertLessThanOrEqual(chip.frame.height, 48, "a compact chip, not a big button")
            XCTAssertLessThan(chip.frame.width, window.width * 0.3, "not a full-width pill")
        }
        let filter = element("timetable.onlyMine")
        XCTAssertEqual(filter.label, "Seulement mes concerts")
        XCTAssertLessThanOrEqual(filter.frame.width, 48, "one small star, not a « Moi » text button")
        XCTAssertGreaterThan(filter.frame.minX, chips[3].frame.maxX, "at the right of the chips")
        XCTAssertFalse(app.navigationBars.buttons["Moi"].exists, "the « Moi » toggle left the navigation bar")

        let stages = ["hellfest-mainstage-1", "hellfest-mainstage-2", "hellfest-temple"]
            .map { element("timetable.stage.\($0)") }
        XCTAssertEqual(stages.map(\.label), ["Mainstage 1", "Mainstage 2", "Temple"])
        XCTAssertLessThan(stages[0].frame.minY, stages[1].frame.minY, "stages one under the other, festival order")
        XCTAssertLessThan(stages[1].frame.minY, stages[2].frame.minY)

        let alice = element("timetable.slot.hellfest-alice-cooper")
        XCTAssertEqual(alice.label, "Alice Cooper, 20:00–21:15")
        XCTAssertLessThanOrEqual(alice.frame.height, 64, "a row of about 52 pt")
        let star = element("timetable.pick.hellfest-alice-cooper")
        XCTAssertEqual(star.label, "Ajouter à ma timetable")
        XCTAssertGreaterThanOrEqual(star.frame.height, 44, "a 44 pt target")
        XCTAssertGreaterThan(star.frame.minX, alice.frame.midX, "the star is at the right of the row")
        XCTAssertFalse(element("timetable.slot.hellfest-iron-maiden").exists, "Friday's sets are not on Thursday")
    }

    func testTheDemoTimesAreSaidToBeExamples() {
        openTimetable()

        let caption = element("timetable.demoCaption")
        XCTAssertTrue(caption.waitForExistence(timeout: uiWait), "demo data: the caption is there")
        XCTAssertTrue(caption.label.contains("Horaires d'exemple"), caption.label)
    }

    func testChoosingAnotherDayShowsItsSets() {
        openTimetable()
        XCTAssertTrue(element("timetable.slot.hellfest-alice-cooper").exists)

        element("timetable.day.1").tap()

        XCTAssertTrue(element("timetable.slot.hellfest-iron-maiden").waitForExistence(timeout: uiWait), "Friday's sets")
        XCTAssertTrue(element("timetable.day.1").isSelected)
        XCTAssertFalse(element("timetable.day.0").isSelected)
        XCTAssertTrue(gone(element("timetable.slot.hellfest-alice-cooper")), "Thursday's sets are gone")
        XCTAssertEqual(element("timetable.slot.hellfest-iron-maiden").label, "Iron Maiden, 18:00–19:15")
    }

    func testTheStarPicksAndUnpicksASet() {
        openTimetable()
        let star = element("timetable.pick.hellfest-alice-cooper")
        XCTAssertFalse(star.isSelected)

        star.tap()

        XCTAssertEqual(star.label, "Retirer de ma timetable")
        XCTAssertTrue(star.isSelected, "picked")
        star.tap()
        XCTAssertEqual(star.label, "Ajouter à ma timetable")
        XCTAssertFalse(star.isSelected)
    }

    func testSeulementMesConcertsKeepsThePickedSetsAndSaysWhenThereIsNone() {
        openTimetable(extra: ["-seedPicks", "hellfest-alice-cooper"])
        let filter = element("timetable.onlyMine")
        XCTAssertTrue(element("timetable.slot.hellfest-bring-me-the-horizon").exists)

        filter.tap()

        XCTAssertTrue(filter.isSelected, "the filter is on")
        XCTAssertTrue(gone(element("timetable.slot.hellfest-bring-me-the-horizon")), "unpicked sets are hidden")
        XCTAssertTrue(element("timetable.slot.hellfest-alice-cooper").exists, "the picked set stays")
        XCTAssertFalse(element("timetable.stage.hellfest-temple").exists, "a stage without picked set is left out")
        XCTAssertTrue(element("timetable.day.3").exists, "the chips stay")

        element("timetable.day.1").tap()

        XCTAssertTrue(element("timetable.empty").waitForExistence(timeout: uiWait), "nothing picked on Friday")
        let empty = element("timetable.empty")
        XCTAssertTrue(empty.label.contains("Aucun concert coché"), empty.label)

        filter.tap()

        XCTAssertTrue(element("timetable.slot.hellfest-iron-maiden").waitForExistence(timeout: uiWait), "filter off")
    }

    func testTappingASetOpensItsArtistPageAndBackComesBack() {
        openTimetable()

        element("timetable.slot.hellfest-alice-cooper").tap()

        XCTAssertTrue(app.navigationBars["Alice Cooper"].waitForExistence(timeout: uiWait), "the artist page")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let alice = element("timetable.slot.hellfest-alice-cooper")
        XCTAssertTrue(alice.waitForExistence(timeout: uiWait), "back on the timetable")
    }

    func testTheSetPlayingNowIsMarked() {
        openTimetable(extra: ["-fakeNow", "2027-06-17T20:30:00+02:00"])

        let now = element("timetable.now.hellfest-alice-cooper")
        XCTAssertTrue(now.waitForExistence(timeout: uiWait), "Alice Cooper plays")
        XCTAssertEqual(now.label, "Maintenant")
        XCTAssertFalse(element("timetable.now.hellfest-limp-bizkit").exists, "Limp Bizkit plays later")
        XCTAssertTrue(element("timetable.day.0").isSelected, "the day playing now is chosen")
    }

    func testTheDayPlayingNowIsChosenOnOpening() {
        openTimetable(extra: ["-fakeNow", "2027-06-18T19:00:00+02:00"])

        XCTAssertTrue(element("timetable.slot.hellfest-iron-maiden").waitForExistence(timeout: uiWait), "Friday's sets")
        XCTAssertTrue(element("timetable.day.1").isSelected)
    }
}
