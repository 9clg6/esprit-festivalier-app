import XCTest

/// STORY-074, friend link and « Mon QR » (written, not run: e2e run nightly; the screens do not exist yet).
/// Launch arguments: the usual `-hasSeenWelcome YES -initialTab home -seedSession apple -seedProfile clem` and the new
/// DEBUG one, assumed: `-openURL <url>`, which hands the URL to the app as `onOpenURL` does (the scenario's friends are
/// Léa DEMO0001, Tom DEMO0002 and DEMO0004, Camille DEMO0003 is a stranger; simulated people only, FR-040).
/// 1. Opening Camille's link selects the Amis tab and shows her sheet (E20) with « Demander en ami ».
/// 2. A dead link shows « Ce lien n'est plus valable » and « Fermer ».
/// 3. E19 « Mon QR »: my name, « Partager mon lien », « Réinitialiser mon lien », which asks first.
@MainActor
final class FriendLinkFlowTests: XCTestCase {
    private var app: XCUIApplication!

    // No setUp override: see FestivalsMapFlowTests (Swift 6.1 isolation).
    private func launchApp(arguments: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-resetDemoState", "YES",
            "-hasSeenWelcome", "YES", "-seedSession", "apple", "-seedProfile", "clem"
        ] + arguments
        app.launch()
    }

    func testAStrangersLinkOpensTheirSheetInTheAmisTab() {
        launchApp(arguments: ["-initialTab", "home", "-openURL", "espritfestivalier://ami/DEMO0003"])

        let ask = app.buttons["Demander en ami"]
        XCTAssertTrue(ask.waitForExistence(timeout: 20), "the person sheet offers « Demander en ami »")
        XCTAssertTrue(app.tabBars.buttons["Amis"].isSelected, "the Amis tab is selected behind the sheet")
    }

    func testADeadLinkSaysSoAndCanBeClosed() {
        launchApp(arguments: ["-initialTab", "home", "-openURL", "espritfestivalier://ami/ZZZZ9999"])

        XCTAssertTrue(app.staticTexts["Ce lien n'est plus valable"].waitForExistence(timeout: 20), "dead link text")
        let close = app.buttons["Fermer"]
        XCTAssertTrue(close.exists, "a way out")
        close.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertFalse(app.staticTexts["Ce lien n'est plus valable"].waitForExistence(timeout: 3), "closed")
    }

    func testMonQRShowsMyLinkAndAsksBeforeResettingIt() {
        launchApp(arguments: ["-initialTab", "friends"])
        let add = app.buttons["Ajouter un ami"]
        XCTAssertTrue(add.waitForExistence(timeout: 20), "« Ajouter un ami » on E18")
        add.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        XCTAssertTrue(app.buttons["Mon QR"].waitForExistence(timeout: 10), "segment « Mon QR »")
        XCTAssertTrue(app.images["QR code de mon lien d'ami"].waitForExistence(timeout: 5), "the QR code, described")
        XCTAssertTrue(app.buttons["Partager mon lien"].exists, "share button")
        let reset = app.buttons["Réinitialiser mon lien"]
        XCTAssertTrue(reset.exists, "reset link")
        reset.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["Réinitialiser ton lien ?"].waitForExistence(timeout: 5), "asks first")
    }
}
