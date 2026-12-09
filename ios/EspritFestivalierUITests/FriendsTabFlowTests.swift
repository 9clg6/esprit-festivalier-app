import XCTest

/// STORY-084 (decision of 2026-12-04): the tab bar is Accueil, Festivals, Mes festivals, Articles, Amis.
/// « Amis » is the Friends screen (E18) and carries the number of waiting requests as its badge.
/// « Profil » is no longer a tab: each tab's root screen has a top-right button labelled « Profil » that opens
/// the Profil screen (E12), found by its title whatever the mechanism (push or sheet).
/// Launch arguments (DEBUG): `-initialTab home|festivals|mine|articles|friends`, `-seedSession apple -seedProfile clem`
/// (demo scenario: one request waiting).
@MainActor
final class FriendsTabFlowTests: XCTestCase {
    private var app: XCUIApplication!

    // No setUp override: see FestivalsMapFlowTests (Swift 6.1 isolation).
    private func launchApp(tab: String) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-resetDemoState", "YES",
            "-hasSeenWelcome", "YES", "-initialTab", tab, "-seedSession", "apple", "-seedProfile", "clem"
        ]
        app.launch()
    }

    private var tabBarTitles: [String] {
        app.tabBars.buttons.allElementsBoundByIndex.map(\.label)
    }

    func testTheTabBarHasAmisAndNoProfil() {
        launchApp(tab: "home")
        XCTAssertTrue(app.tabBars.buttons["Amis"].waitForExistence(timeout: uiWait), "tab Amis")
        XCTAssertFalse(app.tabBars.buttons["Profil"].exists, "Profil is no longer a tab")
        XCTAssertEqual(app.tabBars.buttons.count, 5, "five tabs")
        for title in ["Accueil", "Festivals", "Mes festivals", "Articles", "Amis"] {
            XCTAssertTrue(app.tabBars.buttons[title].exists, "tab \(title)")
        }
    }

    func testAmisShowsTheNumberOfWaitingRequestsAsItsBadge() {
        launchApp(tab: "home")
        let tab = app.tabBars.buttons["Amis"]
        XCTAssertTrue(tab.waitForExistence(timeout: uiWait))
        let badged = NSPredicate(format: "value == '1' OR value BEGINSWITH '1 '")
        let wait = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: badged, object: tab)], timeout: uiWait)
        XCTAssertEqual(wait, .completed, "badge « 1 » on Amis, got \(String(describing: tab.value))")
    }

    func testTappingAmisShowsTheFriendsScreen() {
        launchApp(tab: "home")
        let tab = app.tabBars.buttons["Amis"]
        XCTAssertTrue(tab.waitForExistence(timeout: uiWait))
        tab.tap()
        XCTAssertTrue(app.navigationBars["Amis"].waitForExistence(timeout: uiWait), "Friends screen E18")
    }

    func testTheInitialTabFriendsOpensAmis() {
        launchApp(tab: "friends")
        XCTAssertTrue(app.navigationBars["Amis"].waitForExistence(timeout: uiWait), "Friends screen E18")
        XCTAssertTrue(app.tabBars.buttons["Amis"].isSelected, "Amis is the selected tab")
    }

    // MARK: the Profil button on each tab root

    private func assertProfilOpensFromRootOf(tab: String, title: String) {
        launchApp(tab: tab)
        XCTAssertTrue(app.tabBars.buttons[title].waitForExistence(timeout: uiWait), "tab \(title)")
        XCTAssertTrue(app.tabBars.buttons[title].isSelected, "\(title) is the selected tab")
        XCTAssertFalse(app.tabBars.buttons["Profil"].exists, "the Profil button is not a tab")
        let button = app.buttons.matching(NSPredicate(format: "label == 'Profil'")).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: uiWait), "top-right « Profil » button on \(title)")
        // Tapped through its coordinate: iOS 18 on CI cannot AX-scroll toolbar items.
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.navigationBars["Profil"].waitForExistence(timeout: uiWait), "Profil opens from \(title)")
    }

    func testProfilOpensFromAccueil() { assertProfilOpensFromRootOf(tab: "home", title: "Accueil") }
    func testProfilOpensFromFestivals() { assertProfilOpensFromRootOf(tab: "festivals", title: "Festivals") }
    func testProfilOpensFromMesFestivals() { assertProfilOpensFromRootOf(tab: "mine", title: "Mes festivals") }
    func testProfilOpensFromArticles() { assertProfilOpensFromRootOf(tab: "articles", title: "Articles") }
    func testProfilOpensFromAmis() { assertProfilOpensFromRootOf(tab: "friends", title: "Amis") }
}
