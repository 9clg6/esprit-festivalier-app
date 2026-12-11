import XCTest

/// Friends tab, variant B « On y va ensemble » (Clément, 2026-12-11; mockup amis-B). Nightly suite, not in the
/// 4-test smoke list. Demo profile: friends Léa, Tom, Noah. Launch: `-seedGoing hellfest,vieilles-charrues`
/// (Léa goes to both, Tom to Vieilles Charrues); the demo catalogue dates are summer 2027, so « cet été » holds.
/// Accessibility identifiers the view must set:
///   `friends.together`               the horizontal carousel (absent when no card)
///   `friends.together.<festivalId>`  one card: ONE button whose label reads the festival name, the date chip and
///                                    the people line, e.g. « Hellfest, 17 – 20 juin, Léa et toi »; its label
///                                    starts with the festival name, never with a friend's name
///   `friends.title`                  the section header « Mes amis (3) » (static text, mixed case)
/// A friend row stays ONE button whose label BEGINS with the name (FriendsConfirmationFlowTests relies on it) and
/// contains the line « 2 festivals cet été · Rock / Metal ». Tapping a card opens the festival sheet E5.
@MainActor
final class FriendsTogetherFlowTests: XCTestCase {
    private var app: XCUIApplication!

    // No setUp override: see FestivalsMapFlowTests (Swift 6.1 isolation).
    private func launchApp(going: [String]) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-resetDemoState", "YES", "-hasSeenWelcome", "YES", "-initialTab", "friends",
            "-seedSession", "apple", "-seedProfile", "clem"
        ] + (going.isEmpty ? [] : ["-seedGoing", going.joined(separator: ",")])
        app.launch()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    func testTheCarouselShowsTheFestivalsWhereIGoWithFriends() {
        launchApp(going: ["hellfest", "vieilles-charrues"])
        let hellfest = element("friends.together.hellfest")
        XCTAssertTrue(hellfest.waitForExistence(timeout: uiWait), "a card for Hellfest")
        XCTAssertTrue(hellfest.label.hasPrefix("Hellfest"), "starts with the festival: \(hellfest.label)")
        XCTAssertTrue(hellfest.label.contains("Léa et toi"), "the people line: \(hellfest.label)")
        let charrues = element("friends.together.vieilles-charrues")
        XCTAssertTrue(charrues.exists, "a card for Vieilles Charrues")
        XCTAssertTrue(charrues.label.contains("Léa, Tom et toi"), "the people line: \(charrues.label)")
        XCTAssertTrue(app.staticTexts["On y va ensemble"].exists, "the section title")
    }

    func testTappingACardOpensTheFestivalSheet() {
        launchApp(going: ["hellfest"])
        let card = element("friends.together.hellfest")
        XCTAssertTrue(card.waitForExistence(timeout: uiWait))
        card.tap()
        XCTAssertTrue(element("festival.whoGoes").waitForExistence(timeout: uiWait), "E5 opens on the festival")
        XCTAssertTrue(app.staticTexts["Hellfest"].exists, "E5 names the festival")
    }

    func testWithoutAnySharedFestivalTheSectionIsHidden() {
        launchApp(going: [])
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Léa'")).firstMatch
            .waitForExistence(timeout: uiWait), "the friends list is there")
        XCTAssertFalse(element("friends.together").exists, "no carousel")
        XCTAssertFalse(app.staticTexts["On y va ensemble"].exists, "no section title")
    }

    func testTheFriendsTitleCountsTheFriendsAndRowsTellTheirSeason() {
        launchApp(going: [])
        let title = element("friends.title")
        XCTAssertTrue(title.waitForExistence(timeout: uiWait), "Mes amis header")
        XCTAssertEqual(title.label, "Mes amis (3)")
        let lea = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Léa'")).firstMatch
        XCTAssertTrue(lea.exists)
        XCTAssertTrue(lea.label.contains("2 festivals cet été · Rock / Metal"), "got \(lea.label)")
    }

    func testTappingAFriendRowStillOpensThePersonSheet() {
        launchApp(going: [])
        let lea = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Léa'")).firstMatch
        XCTAssertTrue(lea.waitForExistence(timeout: uiWait))
        lea.tap()
        XCTAssertTrue(app.buttons["Plus d'actions"].waitForExistence(timeout: uiWait), "the person sheet")
    }
}
