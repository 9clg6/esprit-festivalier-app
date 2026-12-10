import XCTest

/// STORY-030 « Mesure d'audience anonyme » (NFR-005). Launch (DEBUG): fresh install, as AboutFlowTests.
/// Not in the CI smoke list (nightly full suite). Look: a discreet switch with one line of explanation,
/// no big button. Accessibility identifiers the Profile must set:
///   `profile.audience.toggle`    the switch, label « Mesure d'audience anonyme », ON by default
///   `profile.audience.caption`   one line saying the measurement is anonymous, not empty
@MainActor
final class AudienceToggleFlowTests: XCTestCase {
    private var app: XCUIApplication!

    // No setUp override: see FestivalsMapFlowTests (Swift 6.1 isolation).
    private func openProfile() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-resetDemoState", "YES", "-hasSeenWelcome", "YES", "-initialTab", "home"]
        app.launch()
        let profile = app.buttons["Profil"]
        XCTAssertTrue(profile.waitForExistence(timeout: uiWait), "Profil button")
        profile.tap()
        XCTAssertTrue(app.navigationBars["Profil"].waitForExistence(timeout: uiWait), "the Profile opens")
    }

    private func scrolled(to identifier: String) -> XCUIElement {
        let target = app.descendants(matching: .any).matching(identifier: identifier).firstMatch
        for _ in 0..<8 where !(target.exists && target.isHittable) { app.swipeUp() }
        return target
    }

    func testTheProfileOffersAnAnonymousMeasurementSwitchOnByDefaultThatCanBeTurnedOff() {
        openProfile()

        let toggle = app.switches["profile.audience.toggle"]
        for _ in 0..<8 where !(toggle.exists && toggle.isHittable) { app.swipeUp() }
        XCTAssertTrue(toggle.exists, "the switch is in the Profile")
        XCTAssertTrue(toggle.label.contains("Mesure d'audience anonyme"), "its label: \(toggle.label)")
        XCTAssertEqual(toggle.value as? String, "1", "on by default")
        XCTAssertFalse(scrolled(to: "profile.audience.caption").label.isEmpty, "one line of explanation")

        // A central tap hits the row's label; the switch is at the right end (as in SocialNotificationsFlowTests).
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()

        XCTAssertEqual(toggle.value as? String, "0", "the user can turn it off")
    }
}
