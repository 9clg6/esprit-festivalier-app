import XCTest

/// STORY-073, E19 « Ajouter un ami » (written, not run: e2e run nightly; the screen does not exist yet).
/// Path: `-initialTab friends` (the « Amis » tab of PR #37: runs after the rebase on it); « Ajouter un ami »
/// (the « ＋ ») opens E19; segment « Pseudo »; typing 3
/// characters lists the people whose pseudo starts that way, each row with its state. Léa (`lea_rock`) is a friend of
/// the demo scenario, so her row says « Amis »; « Retrouver mes contacts » is a button, never started on its own.
@MainActor
final class AddFriendFlowTests: XCTestCase {
    private var app: XCUIApplication!

    // No setUp override: see FestivalsMapFlowTests (Swift 6.1 isolation).
    private func launchApp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-resetDemoState", "YES",
            "-hasSeenWelcome", "YES", "-initialTab", "friends", "-seedSession", "apple", "-seedProfile", "clem"
        ]
        app.launch()
    }

    private func openAddFriend() {
        let add = app.buttons["Ajouter un ami"]
        XCTAssertTrue(add.waitForExistence(timeout: uiWait), "« Ajouter un ami » on E18")
        add.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Pseudo"].waitForExistence(timeout: uiWait), "E19 segments")
    }

    func testThePseudoSearchStartsAtThreeCharactersAndShowsEachRowState() {
        launchApp()
        openAddFriend()
        app.buttons["Pseudo"].tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: uiWait), "search field")

        field.tap()
        field.typeText("le")
        XCTAssertFalse(app.staticTexts["Aucun résultat"].exists, "nothing is searched under 3 characters")
        field.typeText("a")

        let listed = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Léa'")).firstMatch
        XCTAssertTrue(listed.waitForExistence(timeout: uiWait), "Léa listed at 3 characters")
        // Wait for the state, never read it once: on a slow runner the accessibility label can lag the screen.
        let friend = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Léa' AND label CONTAINS 'Amis'"))
            .firstMatch
        XCTAssertTrue(friend.waitForExistence(timeout: uiWait), "her row shows she is already a friend")
    }

    func testTheAddressBookIsNotReadUntilTheButtonIsTapped() {
        launchApp()
        openAddFriend()
        app.buttons["Numéro"].tap()

        XCTAssertTrue(app.buttons["Retrouver mes contacts"].waitForExistence(timeout: uiWait), "explicit button")
        XCTAssertFalse(app.alerts.firstMatch.exists, "no permission prompt before the tap")
    }
}
