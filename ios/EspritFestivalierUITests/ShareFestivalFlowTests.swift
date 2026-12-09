import XCTest

/// STORY-085 « Partager un festival » (decision of 2026-12-04; written, not run: e2e run nightly).
/// Launch arguments (DEBUG): `-hasSeenWelcome YES -initialTab home`, and `-openURL <url>` (STORY-074).
/// Assumed: the festival sheet (E5) has a top-right « Partager » toolbar button (it opens the iOS share sheet);
/// `espritfestivalier://festival/<id>` opens E5 in the Festivals tab, signed in or not; an unknown id shows
/// « Ce festival n'est plus dans l'app ».
/// 1. `-openURL espritfestivalier://festival/hellfest`: the Festivals tab is selected and E5 shows « Partager ».
/// 2. Same link, signed out (no `-seedSession`): E5 opens too, festivals are public.
/// 3. An unknown id: the notice, and the app is still usable (tab bar there); its ✕ « Fermer » closes it.
/// 4. A festival link opened while E5 is presented replaces it (the system opens the URL, as a tapped link does).
@MainActor
final class ShareFestivalFlowTests: XCTestCase {
    private var app: XCUIApplication!

    // No setUp override: see FestivalsMapFlowTests (Swift 6.1 isolation).
    private func launchApp(signedIn: Bool, openURL: String) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-resetDemoState", "YES", "-hasSeenWelcome", "YES", "-initialTab", "home", "-openURL", openURL
        ] + (signedIn ? ["-seedSession", "apple", "-seedProfile", "clem"] : [])
        app.launch()
    }

    func testAFestivalLinkOpensTheFestivalSheetWithAShareButton() {
        launchApp(signedIn: true, openURL: "espritfestivalier://festival/hellfest")

        let share = app.buttons["Partager"]
        XCTAssertTrue(share.waitForExistence(timeout: uiWait), "E5 has a « Partager » button")
        XCTAssertTrue(app.tabBars.buttons["Festivals"].isSelected, "the Festivals tab is selected")
        XCTAssertTrue(share.isHittable, "the button can be tapped")
    }

    func testAFestivalLinkWorksSignedOut() {
        launchApp(signedIn: false, openURL: "espritfestivalier://festival/hellfest")

        XCTAssertTrue(app.buttons["Partager"].waitForExistence(timeout: uiWait), "E5 opens without an account")
    }

    func testAnUnknownFestivalLinkSaysItIsGone() {
        launchApp(signedIn: true, openURL: "espritfestivalier://festival/no-such-festival")

        XCTAssertTrue(app.staticTexts["Ce festival n'est plus dans l'app"].waitForExistence(timeout: uiWait), "notice")
        XCTAssertFalse(app.buttons["Partager"].exists, "no sheet opened")
        XCTAssertTrue(app.tabBars.buttons["Festivals"].exists, "the app is still there")
    }

    func testTheNoticeForAnUnknownFestivalCanBeClosed() {
        launchApp(signedIn: true, openURL: "espritfestivalier://festival/no-such-festival")

        let notice = app.staticTexts["Ce festival n'est plus dans l'app"]
        XCTAssertTrue(notice.waitForExistence(timeout: uiWait), "notice")
        let close = app.buttons["Fermer"]
        XCTAssertTrue(close.exists, "a way out")
        close.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertFalse(notice.waitForExistence(timeout: 3), "closed")
        XCTAssertTrue(app.tabBars.buttons["Festivals"].isHittable, "back on the app")
    }

    func testAFestivalLinkOpenedOverAPresentedSheetReplacesIt() {
        launchApp(signedIn: true, openURL: "espritfestivalier://festival/hellfest")
        XCTAssertTrue(app.staticTexts["Hellfest"].waitForExistence(timeout: uiWait), "E5 of Hellfest is presented")

        XCUIDevice.shared.system.open(URL(string: "espritfestivalier://festival/eurockeennes")!)
        // The system may ask before opening a custom scheme.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let confirm = springboard.alerts.buttons.element(boundBy: springboard.alerts.buttons.count - 1)
        if springboard.alerts.firstMatch.waitForExistence(timeout: 3) { confirm.tap() }

        XCTAssertTrue(app.staticTexts["Les Eurockéennes"].waitForExistence(timeout: uiWait), "E5 of the new festival")
        XCTAssertFalse(app.staticTexts["Hellfest"].exists, "the first sheet is gone")
        XCTAssertTrue(app.buttons["Partager"].exists, "still a festival sheet")
    }
}
