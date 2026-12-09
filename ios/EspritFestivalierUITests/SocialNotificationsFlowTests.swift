import XCTest

/// STORY-077 « Notifications du social » (FR-045; written, not run: e2e run nightly).
/// 1. Profil (E12) lists two switches, « Invitations » and « Amis », on by default; they can be switched off.
///    They are reached with the top-right « Profil » button of a tab root (STORY-084).
/// 2. After the social profile is created (E22), the « Ne rate rien » sheet (E14) is proposed if the
///    notifications were never proposed (UX E22; PRD FR-045). Fresh simulator: no iOS answer yet. A
///    simulator that already answered the iOS prompt never shows the sheet (`status != notDetermined`).
/// Showing it once only (the favorite and « J'y vais ! » triggers share one « already asked » memory, see the
/// 2026-12-04 note) is the existing `offerPermission` guard; it has no unit seam, so the implementer keeps it.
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
            "-resetDemoState", "YES", "-hasSeenWelcome", "YES", "-initialTab", tab, "-seedSession", "apple"
        ] + (seedProfile ? ["-seedProfile", "clem"] : [])
        app.launch()
    }

    func testProfilHasTheInvitationsAndAmisSwitchesOnByDefault() {
        launchApp(tab: "home", seedProfile: true)
        let profile = app.buttons["Profil"]
        XCTAssertTrue(profile.waitForExistence(timeout: 20), "Profil button")
        profile.tap()

        let invitations = app.switches["Invitations"]
        let friends = app.switches["Amis"]
        XCTAssertTrue(invitations.waitForExistence(timeout: 10), "switch Invitations")
        XCTAssertTrue(friends.exists, "switch Amis")
        XCTAssertEqual(invitations.value as? String, "1", "Invitations on by default")
        XCTAssertEqual(friends.value as? String, "1", "Amis on by default")

        invitations.tap()
        XCTAssertEqual(invitations.value as? String, "0", "Invitations switched off")
        XCTAssertEqual(friends.value as? String, "1", "Amis untouched")
    }

    func testCreatingTheProfileProposesNeRateRienOnce() {
        launchApp(tab: "friends", seedProfile: false)
        let create = app.buttons["Créer mon profil"]
        XCTAssertTrue(create.waitForExistence(timeout: 20), "E18 without profile")
        create.tap()

        let pseudo = app.textFields["pseudo"]
        XCTAssertTrue(pseudo.waitForExistence(timeout: 10), "E22 pseudo field")
        pseudo.tap()
        pseudo.typeText("marie.test")
        let name = app.textFields["Nom affiché"]
        name.tap()
        name.typeText("Marie")
        app.switches.firstMatch.tap() // « J'ai 15 ans ou plus »
        app.buttons["Créer mon profil"].tap()

        XCTAssertTrue(app.staticTexts["Ne rate rien"].waitForExistence(timeout: 15), "E14 after the profile")
        app.buttons["Plus tard"].tap()
        XCTAssertFalse(app.staticTexts["Ne rate rien"].waitForExistence(timeout: 2), "the sheet closes")
    }
}
