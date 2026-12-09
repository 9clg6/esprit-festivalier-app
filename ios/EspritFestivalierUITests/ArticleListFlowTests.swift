import XCTest

/// STORY-059 « Pages liste et articles d'un festival » (FR-032, UX E5; local only, not in the PR smoke set).
/// Launch arguments (DEBUG): `-resetDemoState YES -hasSeenWelcome YES -initialTab home`, `-openURL <url>` (STORY-074),
/// and, assumed, `-articleListSource mock`: the list pages come from `MockArticleListSource` (the bundled demo
/// articles) instead of the site, so the test needs no network.
/// Assumed: Hellfest (a festival of the catalogue with a page on the site) opens E5 through
/// `espritfestivalier://festival/hellfest`; E5 has a section headed « Articles » whose cards show the article title.
/// 1. E5 shows an « Articles » section with the articles of the festival.
/// 2. E5 has no « Lire sur Esprit Festivalier ↗ » link any more.
/// 3. The section shows at most 3 cards (the mock has 10 articles) and its « Tout voir » (the one under the
///    « Articles » heading; « Programmation » has its own) opens the generic list screen, titled with the
///    festival's name, which lists the articles beyond the third; back returns to E5.
@MainActor
final class ArticleListFlowTests: XCTestCase {
    private var app: XCUIApplication!
    private let demoTitle = "Sum 41, la suite en solo ! Deryck Whibley revient au Bataclan"

    // No setUp override: see FestivalsMapFlowTests (Swift 6.1 isolation).
    private func openFestivalSheet() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-resetDemoState", "YES", "-hasSeenWelcome", "YES", "-initialTab", "home",
            "-articleListSource", "mock", "-openURL", "espritfestivalier://festival/hellfest"
        ]
        app.launch()
        XCTAssertTrue(app.staticTexts["Hellfest"].waitForExistence(timeout: 15), "E5 of Hellfest is open")
    }

    /// Swipes up (at most 10 times) until `element` exists.
    private func scroll(to element: XCUIElement) {
        for _ in 0..<10 where !element.exists { app.swipeUp() }
    }

    func testTheFestivalSheetHasAnArticlesSectionWithItsArticles() {
        openFestivalSheet()

        let heading = app.staticTexts["Articles"]
        scroll(to: heading)
        XCTAssertTrue(heading.exists, "E5 has an « Articles » section")
        let titled = NSPredicate(format: "label CONTAINS %@", demoTitle)
        let card = app.descendants(matching: .any).matching(titled).firstMatch
        scroll(to: card)
        XCTAssertTrue(card.waitForExistence(timeout: 10), "the section lists an article")
    }

    func testTheFestivalSheetNoLongerSendsToTheSite() {
        openFestivalSheet()
        for _ in 0..<8 { app.swipeUp() }

        let label = NSPredicate(format: "label CONTAINS 'Lire sur Esprit Festivalier'")
        let link = app.descendants(matching: .any).matching(label).firstMatch
        XCTAssertFalse(link.exists, "no « Lire sur Esprit Festivalier ↗ » link")
    }

    /// The « Tout voir » of the « Articles » section: the first one below its heading.
    private func seeAllOfArticles(heading: XCUIElement) -> XCUIElement {
        let candidates = app.buttons.matching(identifier: "Tout voir").allElementsBoundByIndex
        return candidates.filter { $0.frame.minY >= heading.frame.minY - 4 }
            .min { $0.frame.minY < $1.frame.minY } ?? app.buttons["Tout voir"].firstMatch
    }

    func testTheSectionShowsThreeCardsAndSeeAllOpensTheWholeList() {
        openFestivalSheet()
        let heading = app.staticTexts["Articles"]
        scroll(to: heading)
        XCTAssertTrue(heading.exists, "E5 has an « Articles » section")
        let superbus = NSPredicate(format: "label CONTAINS 'Superbus'")
        let fourth = app.descendants(matching: .any).matching(superbus).firstMatch
        XCTAssertFalse(fourth.exists, "the fourth article is not in the section")

        let seeAll = seeAllOfArticles(heading: heading)
        XCTAssertTrue(seeAll.waitForExistence(timeout: 5), "« Tout voir » under the heading")
        seeAll.tap()

        let bar = app.navigationBars["Hellfest"]
        XCTAssertTrue(bar.waitForExistence(timeout: 10), "the list screen is titled Hellfest")
        scroll(to: fourth)
        XCTAssertTrue(fourth.exists, "the list holds the articles beyond the third")

        bar.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["Articles"].waitForExistence(timeout: 10), "back on E5")
    }
}
