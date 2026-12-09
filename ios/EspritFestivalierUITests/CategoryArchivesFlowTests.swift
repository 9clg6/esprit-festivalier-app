import XCTest

/// STORY-062 « Archives par rubrique » (FR-031; local only, not in the PR smoke set).
/// Launch arguments (DEBUG): `-resetDemoState YES -hasSeenWelcome YES -initialTab articles` and
/// `-articleListSource mock`: the category pages come from `MockArticleListSource`, whose « programmation »
/// archive is « Archive Programmation 1 » … « Archive Programmation 5 » (pages of 10 in the app: all on page 1).
/// The feed itself is the site's (the app always reads it live): this test needs the network and at least one
/// Programmation article in the feed.
/// 1. With the « Programmations » chip selected, scrolling to the end of the list shows the archive: a card
///    titled « Archive Programmation 1 ».
/// 2. With « Tout » selected, scrolling to the end shows no archive card (only a section has an archive).
@MainActor
final class CategoryArchivesFlowTests: XCTestCase {
    private var app: XCUIApplication!

    // No setUp override: see FestivalsMapFlowTests (Swift 6.1 isolation).
    private func openArticles() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-resetDemoState", "YES", "-hasSeenWelcome", "YES", "-initialTab", "articles",
            "-articleListSource", "mock"
        ]
        app.launch()
        XCTAssertTrue(app.navigationBars["Articles"].waitForExistence(timeout: 15), "the Articles tab is open")
    }

    private var archiveCard: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Archive Programmation 1'"))
            .firstMatch
    }

    /// Swipes up (at most 25 times) until `element` is on screen.
    private func scroll(to element: XCUIElement) {
        for _ in 0..<25 where !element.isHittable { app.swipeUp() }
    }

    func testScrollingToTheEndOfASectionLoadsOlderArticles() {
        openArticles()
        app.buttons["Programmations"].tap()

        scroll(to: archiveCard)

        XCTAssertTrue(archiveCard.waitForExistence(timeout: 10), "an older Programmation article appears at the end")
    }

    func testTheAllTabHasNoArchive() {
        openArticles()

        for _ in 0..<8 { app.swipeUp() }

        XCTAssertFalse(archiveCard.exists, "no archive under « Tout »")
    }
}
