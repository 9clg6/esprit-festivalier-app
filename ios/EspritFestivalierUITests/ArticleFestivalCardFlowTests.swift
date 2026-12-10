import XCTest

/// TestFlight feedback 2026-12-10: an article that announces a lineup must lead clearly to the festival in the app
/// (the small « · Hellfest ↗ » in the meta row went unnoticed). Local only, not in the PR smoke set.
/// Launch arguments (DEBUG): `-resetDemoState YES -hasSeenWelcome YES -initialTab home`,
/// `-openURL <article address>` (STORY-074), and, assumed, `-articleContentSource mock`: the article text comes from
/// `MockArticleContentSource` instead of the site (no network).
/// FIXTURE THE WORKER MUST ADD: today `MockArticleContentSource` returns `festival: nil` for every article and
/// is not wired in `AppEnvironment`. With `-articleContentSource mock` (DEBUG), the demo article
/// « Terres du Son 2027 : Orelsan, Vald et Christophe Maé… » (…-10672/) must come back with
/// `festival: FestivalRef(slug: "hellfest", name: "Hellfest")` (in the demo catalogue, with a demo lineup).
/// Needs: at the end of the article body, a card whose button is named « Voir la programmation »; it opens the
/// lineup screen, whose navigation bar is titled with the festival (« Hellfest »); back returns to the article.
@MainActor
final class ArticleFestivalCardFlowTests: XCTestCase {
    private var app: XCUIApplication!
    private let article = "https://esprit-festivalier.fr/"
        + "terres-du-son-2027-orelsan-vald-et-christophe-mae-en-tetes-d-affiche-10672/"

    func testAnArticleCitingAFestivalEndsWithACardThatOpensItsLineup() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-resetDemoState", "YES", "-hasSeenWelcome", "YES", "-initialTab", "home",
            "-articleContentSource", "mock", "-openURL", article
        ]
        app.launch()

        let card = app.buttons["Voir la programmation"]
        for _ in 0..<10 where !card.exists || !card.isHittable { app.swipeUp() }
        XCTAssertTrue(
            card.waitForExistence(timeout: uiWait), "the end of the article has a « Voir la programmation » card")
        XCTAssertTrue(app.staticTexts["Hellfest"].exists, "the card names the festival")

        card.tap()
        XCTAssertTrue(
            app.navigationBars["Hellfest"].waitForExistence(timeout: uiWait), "the lineup of Hellfest is open")
        app.navigationBars["Hellfest"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(card.waitForExistence(timeout: uiWait), "back on the article")
    }
}
