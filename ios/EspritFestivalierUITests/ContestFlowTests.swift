import XCTest

/// STORY-046 « Jeux concours » in demo mode (FR-022, FR-007; UX Phase 2 « Concours »; written, not run: e2e run
/// nightly, NOT in the PR smoke set). No server, no draw (STORY-047). The demo contest is `vieilles-charrues-pass`
/// on Les Vieilles Charrues (the only demo partner with the `jeu-concours` tier); Hellfest has none.
/// Launch arguments (DEBUG): `-resetDemoState YES` (first launch only), `-hasSeenWelcome YES`, `-initialTab home`,
/// `-seedSession apple -seedProfile clem` (signed in), `-fakeNow <ISO date>`,
/// `-openURL espritfestivalier://festival/vieilles-charrues`.
/// Entry points (decision): the festival sheet (E5) shows ONE plain row « Jeu concours » (`festival.contest`, a
/// button) when the festival has a contest; Home shows the open contest as a hero card (`home.contestHero`, absent
/// without open contest; redesign 2026-12-11, was a « Jeux concours » block of plain rows).
/// Accessibility identifiers of the contest screen:
///   `contest.prize.title`   the prize title; `contest.endDate` the end date (label contains « Jusqu'au »)
///   `contest.rules`         the rules text, readable without signing in
///   `contest.optIn`         a switch « Recevoir les nouvelles de <festival> », OFF at first, not required
///   `contest.participate`   the button « Participer »; absent once participating and when the contest is over
///   `contest.status`        « Tu participes · résultat le <date> », or « Concours terminé »
/// 1. The festival sheet opens the contest: prize, end date and rules are visible before participating (signed out);
///    the opt-in is off; nothing is paid (no « € » on the screen).
/// 2. Signed out, « Participer » asks to sign in (the sign-in sheet) and does not participate.
/// 3. Signed in, « Participer » (opt-in untouched) shows « Tu participes · résultat le … » and removes the button;
///    after a relaunch (no reset) it is still there.
/// 4. After the end day (`-fakeNow`) the screen says « Concours terminé » and offers no participation.
/// 5. Home shows the open contest as a hero card (see ContestRedesignFlowTests);
///    tapping it opens the contest screen. Hellfest's sheet has no contest row.
@MainActor
final class ContestFlowTests: XCTestCase {
    private var app: XCUIApplication!

    // No setUp override: see FestivalsMapFlowTests (Swift 6.1 isolation).
    private func launchApp(
        reset: Bool = true, signedIn: Bool = false, now: String? = nil,
        tab: String = "home", opening festival: String? = nil
    ) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-initialTab", tab]
            + (reset ? ["-resetDemoState", "YES"] : [])
            + (signedIn ? ["-seedSession", "apple", "-seedProfile", "clem"] : [])
            + (now.map { ["-fakeNow", $0] } ?? [])
            + (festival.map { ["-openURL", "espritfestivalier://festival/\($0)"] } ?? [])
        app.launch()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func openContestFromTheSheet() {
        let row = element("festival.contest")
        XCTAssertTrue(row.waitForExistence(timeout: uiWait), "the contest row on the festival sheet")
        row.tap()
        XCTAssertTrue(element("contest.prize.title").waitForExistence(timeout: uiWait), "the contest screen")
    }

    func testTheRulesPrizeAndEndDateAreReadableBeforeParticipatingAndNothingIsPaid() {
        launchApp(opening: "vieilles-charrues")
        openContestFromTheSheet()

        XCTAssertFalse(element("contest.prize.title").label.isEmpty, "the prize title")
        XCTAssertTrue(element("contest.endDate").label.contains("Jusqu'au"), element("contest.endDate").label)
        // Redesign: the rules are collapsed behind « Lire le règlement » but stay readable signed out.
        element("contest.rulesToggle").tap()
        XCTAssertTrue(element("contest.rules").waitForExistence(timeout: uiWait), "the rules, once opened")
        XCTAssertFalse(element("contest.rules").label.isEmpty, "the rules, signed out")
        XCTAssertTrue(app.buttons["Participer"].exists, "Participer")
        let optIn = element("contest.optIn")
        XCTAssertTrue(optIn.exists, "the opt-in to the festival's communications")
        XCTAssertEqual(optIn.value as? String, "0", "not pre-checked")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '€'")).firstMatch.exists, "free")
    }

    func testSignedOutParticiperAsksToSignInAndDoesNotParticipate() {
        launchApp(opening: "vieilles-charrues")
        openContestFromTheSheet()

        app.buttons["Participer"].tap()

        let withEmail = app.buttons["Continuer avec un e-mail"]
        XCTAssertTrue(withEmail.waitForExistence(timeout: uiWait), "the sign-in sheet")
        withEmail.tap()
        XCTAssertTrue(app.textFields["Adresse e-mail"].waitForExistence(timeout: uiWait), "the e-mail field")
        XCTAssertFalse(element("contest.status").exists, "not participating yet")
    }

    func testParticipatingShowsTheResultDayRemovesTheButtonAndSurvivesARelaunch() {
        launchApp(signedIn: true, opening: "vieilles-charrues")
        openContestFromTheSheet()

        app.buttons["Participer"].tap()

        let status = element("contest.status")
        XCTAssertTrue(status.waitForExistence(timeout: uiWait), "the participation status")
        XCTAssertTrue(status.label.hasPrefix("Tu participes · résultat le "), status.label)
        XCTAssertFalse(app.buttons["Participer"].exists, "the button is gone")

        app.terminate()
        launchApp(reset: false, signedIn: true, opening: "vieilles-charrues")
        openContestFromTheSheet()
        XCTAssertTrue(element("contest.status").waitForExistence(timeout: uiWait), "kept after the relaunch")
        XCTAssertTrue(element("contest.status").label.hasPrefix("Tu participes · résultat le "))
        XCTAssertFalse(app.buttons["Participer"].exists, "still one participation per account")
    }

    func testAfterTheEndDayTheContestIsOverAndOffersNoParticipation() {
        launchApp(signedIn: true, now: "2027-07-20T12:00:00+02:00", opening: "vieilles-charrues")
        openContestFromTheSheet()

        XCTAssertEqual(element("contest.status").label, "Concours terminé")
        XCTAssertFalse(app.buttons["Participer"].exists, "no participation once over")
    }

    func testHomeListsTheOpenContestAndTheNonContestFestivalHasNoRow() {
        launchApp()
        // Redesign: the open contest is a hero card (`home.contestHero`), no longer a plain row.
        let hero = element("home.contestHero")
        XCTAssertTrue(hero.waitForExistence(timeout: uiWait), "the contest hero card on Home")
        hero.tap()
        XCTAssertTrue(element("contest.prize.title").waitForExistence(timeout: uiWait), "the contest screen")

        app.terminate()
        launchApp(opening: "hellfest")
        XCTAssertTrue(app.buttons["J'y vais"].firstMatch.waitForExistence(timeout: uiWait), "Hellfest's sheet")
        XCTAssertFalse(element("festival.contest").exists, "Hellfest has no contest")
    }
}
