import XCTest

/// STORY-093 « Fiche festival : nouvelle mise en page » (E5; mockup A2 validated on 2026-12-09).
/// Local only: run on the simulator `3E7B273B-086C-4F83-B0DE-74FB72D6C86E`, not in the smoke set, not nightly yet.
/// Launch arguments (DEBUG): `-resetDemoState YES -hasSeenWelcome YES -initialTab home -openURL
/// espritfestivalier://festival/hellfest`; signed in: `-seedSession apple -seedProfile clem` (the new profile's
/// scenario gives one invitation from Léa to Hellfest, and Léa goes to Hellfest).
/// Accessibility identifiers the view must set:
///   `festival.tile.tickets`, `festival.tile.going`, `festival.tile.directions`, `festival.tile.website`
///       (the four tiles; labels « Billets », « J'y vais » (trait selected when on), « Itinéraire », « Site »)
///   `festival.invitation` (the one compact row, label « Léa t'invite »),
///   `festival.invitation.accept` (label « J'y vais »), `festival.invitation.decline` (label « Non »)
///   `festival.whoGoes` (the one « Qui y va » row; its label starts with « Léa »)
///   `festival.lineup` (the « N artistes › » control of « Programmation »; opens the lineup)
///   `festival.timetable.seeAll` (« Tout voir › »), `festival.dayCard.<index from 0>` (a day card, one label
///   that reads the day, the headliners and « + n concert(s) »)
/// 1. Four equal compact tiles on one row, none of them a full-width pill; day cards and « Tout voir » there.
/// 2. A pending invitation is one row with « J'y vais » / « Non »; answering removes it and turns the tile on.
/// 3. The screen after E5 has a back button named « Hellfest », not « Retour ».
@MainActor
final class FestivalSheetFlowTests: XCTestCase {
    private var app: XCUIApplication!

    // No setUp override: see FestivalsMapFlowTests (Swift 6.1 isolation).
    private func launchApp(signedIn: Bool) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-resetDemoState", "YES", "-hasSeenWelcome", "YES", "-initialTab", "home",
            "-openURL", "espritfestivalier://festival/hellfest"
        ] + (signedIn ? ["-seedSession", "apple", "-seedProfile", "clem"] : [])
        app.launch()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func gone(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    func testTheActionsAreOneRowOfFourEqualCompactTiles() {
        launchApp(signedIn: false)

        let tiles = ["tickets", "going", "directions", "website"].map { element("festival.tile.\($0)") }
        XCTAssertTrue(tiles[0].waitForExistence(timeout: 20), "E5 shows the « Billets » tile")
        for tile in tiles { XCTAssertTrue(tile.exists, "tile \(tile.identifier)") }

        let window = app.windows.firstMatch.frame
        let frames = tiles.map(\.frame)
        for frame in frames {
            XCTAssertEqual(frame.minY, frames[0].minY, accuracy: 2, "one row")
            XCTAssertEqual(frame.width, frames[0].width, accuracy: 2, "equal tiles")
            XCTAssertLessThan(frame.width, window.width * 0.4, "compact, not a full-width pill")
            XCTAssertLessThanOrEqual(frame.height, 70, "about 54 pt high")
        }
        XCTAssertEqual(tiles[0].label, "Billets, site externe", "the ticket tile says it leaves the app")
        XCTAssertEqual(tiles[1].label, "J'y vais")
        XCTAssertEqual(tiles[2].label, "Itinéraire")
        XCTAssertEqual(tiles[3].label, "Site")

        let firstDay = element("festival.dayCard.0")
        XCTAssertTrue(firstDay.waitForExistence(timeout: 5), "a card per day of the timetable")
        XCTAssertTrue(firstDay.label.contains("17 juin"), "the first day of Hellfest: \(firstDay.label)")
        XCTAssertTrue(firstDay.label.contains("+ 1 concert"), "3 sets that day, 2 headliners: \(firstDay.label)")
        XCTAssertTrue(element("festival.timetable.seeAll").exists, "« Tout voir › » leads to the timetable")
        XCTAssertTrue(element("festival.lineup").exists, "« N artistes › » leads to the lineup")
    }

    func testAPendingInvitationIsOneCompactRowAndAnsweringRemovesIt() {
        launchApp(signedIn: true)

        let row = element("festival.invitation")
        XCTAssertTrue(row.waitForExistence(timeout: 25), "Léa's invitation shows on E5")
        XCTAssertTrue(row.label.contains("Léa t'invite"), "one line: \(row.label)")
        let accept = element("festival.invitation.accept")
        let decline = element("festival.invitation.decline")
        XCTAssertEqual(accept.label, "J'y vais")
        XCTAssertEqual(decline.label, "Non")
        XCTAssertLessThan(row.frame.height, 80, "a compact row, not a card with two big buttons")
        XCTAssertTrue(element("festival.whoGoes").exists, "Léa goes: the « Qui y va » row")
        XCTAssertTrue(element("festival.whoGoes").label.hasPrefix("Léa"), "\(element("festival.whoGoes").label)")
        XCTAssertFalse(element("festival.tile.going").isSelected, "I do not go yet")
        let goingButtons = app.buttons.matching(NSPredicate(format: "label == %@", "J'y vais"))
        XCTAssertEqual(goingButtons.count, 2, "the tile and the invitation's action; no third button in « Qui y va »")

        accept.tap()

        XCTAssertTrue(gone(row), "answered: the row is gone")
        XCTAssertTrue(element("festival.tile.going").isSelected, "I go now")
        XCTAssertEqual(goingButtons.count, 1, "only the tile remains")
    }

    func testTheScreenAfterTheFestivalSheetHasABackButtonNamedAfterTheFestival() {
        launchApp(signedIn: false)

        let lineup = element("festival.lineup")
        XCTAssertTrue(lineup.waitForExistence(timeout: 20), "the lineup control")
        lineup.tap()

        XCTAssertTrue(app.navigationBars.buttons["Hellfest"].waitForExistence(timeout: 10), "« ‹ Hellfest »")
        XCTAssertFalse(app.navigationBars.buttons["Retour"].exists, "not « ‹ Retour »")
    }
}
