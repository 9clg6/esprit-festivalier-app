import XCTest

/// STORY-072: blocking and removing a friend ask first (UX E18, E20); nothing changes before the confirm button.
/// The mock keeps its state on disk for the whole run: a confirmed block or removal outlives the launch.
/// So the two confirmed flows use Léa and Tom, and the two cancelled flows use Noah, who stays a friend.
/// Launch arguments (DEBUG): `-seedSession apple -seedProfile clem` sign in with a profile,
/// `-initialTab friends` opens E18 (the Amis tab).
@MainActor
final class FriendsConfirmationFlowTests: XCTestCase {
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

    private func person(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    private func openSheet(of name: String) {
        let row = person(name)
        XCTAssertTrue(row.waitForExistence(timeout: 20), "\(name) listed under Mes amis")
        row.tap()
        XCTAssertTrue(app.buttons["Plus d'actions"].waitForExistence(timeout: 10), "menu in the sheet of \(name)")
    }

    private func choose(_ item: String) {
        // Tapped through its coordinate: on iOS 18 (Xcode 16.4) the element's own tap fails in the sheet's toolbar
        // (hit point {-1, -1} after "scroll to visible" by AX action), although the button exists with a frame.
        app.buttons["Plus d'actions"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let entry = app.buttons[item]
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "menu item \(item)")
        entry.tap()
    }

    private func dialogButton(_ name: String) -> XCUIElement {
        app.sheets.buttons[name].exists ? app.sheets.buttons[name] : app.buttons[name]
    }

    func testBlockingAFriendAfterConfirmingRemovesThemFromFriends() {
        launchApp()
        openSheet(of: "Léa")
        choose("Bloquer")
        XCTAssertTrue(app.staticTexts["Bloquer Léa ?"].waitForExistence(timeout: 5), "confirmation title")
        let confirm = dialogButton("Bloquer")
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()

        XCTAssertTrue(app.buttons["Plus d'actions"].waitForNonExistence(timeout: 10), "sheet closed")
        XCTAssertTrue(app.buttons["Débloquer Léa"].waitForExistence(timeout: 10), "Léa under blocked people")
        XCTAssertFalse(person("Léa").exists, "Léa left Mes amis")
    }

    func testCancellingTheBlockKeepsTheFriend() {
        launchApp()
        openSheet(of: "Noah")
        choose("Bloquer")
        XCTAssertTrue(app.staticTexts["Bloquer Noah ?"].waitForExistence(timeout: 5), "confirmation title")
        let cancel = dialogButton("Annuler")
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.tap()

        XCTAssertTrue(app.staticTexts["Bloquer Noah ?"].waitForNonExistence(timeout: 5), "confirmation dismissed")
        XCTAssertTrue(app.buttons["Plus d'actions"].exists, "sheet still open")
        app.buttons["Fermer"].tap()
        XCTAssertTrue(person("Noah").waitForExistence(timeout: 10), "Noah still a friend")
        XCTAssertFalse(app.buttons["Débloquer Noah"].exists, "Noah not blocked")
    }

    func testRemovingAFriendAfterConfirmingDropsThem() {
        launchApp()
        openSheet(of: "Tom")
        choose("Retirer")
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Retirer Tom'")).firstMatch
                .waitForExistence(timeout: 5), "confirmation title")
        let confirm = dialogButton("Retirer")
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()

        // The sheet stays open on the person, no longer a friend; closing it shows the list without Tom.
        XCTAssertTrue(app.buttons["Demander en ami"].waitForExistence(timeout: 10), "Tom is no longer a friend")
        app.buttons["Fermer"].tap()
        XCTAssertTrue(person("Noah").waitForExistence(timeout: 10), "back on the list")
        XCTAssertFalse(person("Tom").exists, "Tom gone from the list")
    }

    func testCancellingTheRemovalKeepsTheFriend() {
        launchApp()
        openSheet(of: "Noah")
        choose("Retirer")
        let cancel = dialogButton("Annuler")
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.tap()

        XCTAssertTrue(cancel.waitForNonExistence(timeout: 5), "confirmation dismissed")
        app.buttons["Fermer"].tap()
        XCTAssertTrue(person("Noah").waitForExistence(timeout: 10), "Noah still a friend")
    }
}
