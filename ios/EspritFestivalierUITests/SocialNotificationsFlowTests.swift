import XCTest

/// STORY-077 « Notifications du social » (FR-045; written, not run: e2e run nightly).
/// 1. Profil (E12) lists two switches, « Invitations » and « Amis », on by default; they can be switched off.
///    They are reached with the top-right « Profil » button of a tab root (STORY-084).
/// 2. After the social profile is created (E22), the « Ne rate rien » sheet (E14) is proposed if the
///    notifications were never proposed (UX E22; PRD FR-045). Fresh simulator: no iOS answer yet. A
///    simulator that already answered the iOS prompt never shows the sheet (`status != notDetermined`).
/// Showing it once only (the favorite and « J'y vais ! » triggers share one « already asked » memory, see the
/// 2026-12-04 note) is the existing `offerPermission` guard; it has no unit seam, so the implementer keeps it.
/// Two states outside the app's data folder leak between tests and runs. (1) The « already asked » memory
/// (`remindersAsked`, UserDefaults): every launch here passes `-remindersAsked NO`, which overrides it, so an
/// earlier « J'y vais » or profile in the suite cannot hide the sheet. (2) The iOS permission: the banner test
/// grants it, and the sheet is only proposed while it is never answered. Until the app can fake the status
/// (needs a DEBUG launch argument), « Ne rate rien » only passes on a simulator whose app was just uninstalled
/// (`simctl uninstall`), and before the banner test (XCTest runs the tests by name).
/// What a tap opens (festival sheet E5 or Amis E18) has no launch argument: it is covered by the unit tests of
/// `SocialNotificationRoute` (EFDomainTests/SocialNotificationTests.swift).
@MainActor
final class SocialNotificationsFlowTests: XCTestCase {
    private var app: XCUIApplication!

    // No setUp override: see FestivalsMapFlowTests (Swift 6.1 isolation).
    private func launchApp(tab: String, seedProfile: Bool) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-resetDemoState", "YES", "-remindersAsked", "NO", "-hasSeenWelcome", "YES",
            "-initialTab", tab, "-seedSession", "apple"
        ] + (seedProfile ? ["-seedProfile", "clem"] : [])
        app.launch()
    }

    func testProfilHasTheInvitationsAndAmisSwitchesOnByDefault() {
        launchApp(tab: "home", seedProfile: true)
        let profile = app.buttons["Profil"]
        XCTAssertTrue(profile.waitForExistence(timeout: uiWait), "Profil button")
        profile.tap()

        let invitations = app.switches["Invitations"]
        let friends = app.switches["Amis"]
        XCTAssertTrue(invitations.waitForExistence(timeout: uiWait), "switch Invitations")
        XCTAssertTrue(friends.exists, "switch Amis")
        XCTAssertEqual(invitations.value as? String, "1", "Invitations on by default")
        XCTAssertEqual(friends.value as? String, "1", "Amis on by default")

        // A Form row: a tap in the middle lands on the label, the switch is at the trailing edge.
        invitations.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        XCTAssertEqual(invitations.value as? String, "0", "Invitations switched off")
        XCTAssertEqual(friends.value as? String, "1", "Amis untouched")
    }

    func testCreatingTheProfileProposesNeRateRienOnce() {
        launchApp(tab: "friends", seedProfile: false)
        let create = app.buttons["Créer mon profil"]
        XCTAssertTrue(create.waitForExistence(timeout: uiWait), "E18 without profile")
        create.tap()

        let pseudo = app.textFields["pseudo"]
        XCTAssertTrue(pseudo.waitForExistence(timeout: uiWait), "E22 pseudo field")
        pseudo.tap()
        pseudo.typeText("marie.rock")
        let name = app.textFields["Nom affiché"]
        name.tap()
        name.typeText("Marie")
        // The keyboard covers the form's button: close it first (« terminé »).
        app.keyboards.buttons["terminé"].tap()
        let form = app.navigationBars["Mon profil"]
        XCTAssertTrue(form.exists, "E22")
        app.switches.firstMatch.tap() // « J'ai 15 ans ou plus »
        // The Amis screen's button stays in the tree behind the sheet, covered: the form's is the hittable one.
        let submit = app.buttons.matching(identifier: "Créer mon profil")
            .allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertNotNil(submit, "the form's button")
        let enabled = NSPredicate(format: "isEnabled == true")
        if let submit {
            XCTAssertEqual(
                XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: enabled, object: submit)], timeout: uiWait),
                .completed, "the form can be submitted")
            submit.tap()
        }

        XCTAssertTrue(app.staticTexts["Ne rate rien"].waitForExistence(timeout: uiWait), "E14 after the profile")
        app.buttons["Plus tard"].tap()
        XCTAssertFalse(app.staticTexts["Ne rate rien"].waitForExistence(timeout: 2), "the sheet closes")
    }

    /// A real local notification end to end (nightly only). Launch 1 gets the iOS permission through
    /// « Ne rate rien » (`-showReminderPrompt`). Launch 2 starts from the demo scenario, which already holds
    /// a received invitation and a received friend request: both are notified once the profile exists, the
    /// banner shows over the app, and a tap on the invitation opens the festival sheet (E5).
    /// No sleep: every wait is a `waitForExistence`. Needs a simulator where the app never answered the
    /// iOS prompt (`simctl uninstall` first), else launch 1 finds no sheet and the permission is whatever it was.
    func testNotificationBannerOfAReceivedInvitationOpensTheFestivalSheet() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-resetDemoState", "YES", "-hasSeenWelcome", "YES", "-showReminderPrompt", "YES"]
        app.launch()
        let enable = app.buttons["Activer"]
        if enable.waitForExistence(timeout: uiWait) {
            enable.tap()
            let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
            if alert.waitForExistence(timeout: uiWait) {
                alert.buttons.matching(NSPredicate(format: "label IN {'Autoriser', 'Allow'}")).firstMatch.tap()
            }
        }
        app.terminate()

        launchApp(tab: "home", seedProfile: true)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let banner = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "t'invite")).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: uiWait), "banner « … t'invite : … »")
        XCTAssertTrue(banner.label.contains("Hellfest"), "the banner names the festival, got \(banner.label)")
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "social-banner"
        shot.lifetime = .keepAlways
        add(shot)

        banner.tap()

        XCTAssertTrue(app.buttons["Partager"].waitForExistence(timeout: uiWait), "E5 is open")
        XCTAssertTrue(app.staticTexts["Hellfest"].exists || app.navigationBars["Hellfest"].exists, "Hellfest sheet")
    }
}
