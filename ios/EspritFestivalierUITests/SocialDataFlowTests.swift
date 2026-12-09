import XCTest

/// STORY-078 « Social : export, suppression, confidentialité » (FR-047; run locally, nightly in CI).
/// Launch arguments (DEBUG): `-resetDemoState YES` (first launch only: a second launch of the same test keeps the
/// data folder), `-seedSession apple -seedProfile clem`, `-seedGoing hellfest`,
/// `-openURL espritfestivalier://festival/hellfest`.
/// 1. « Supprimer mon compte » asks first (title « Supprimer ton compte ? ») and its text names the profile, the
///    friends, the invitations and « J'y vais ! » (UX E12, FR-047). « Annuler » keeps the account.
/// 2. After the confirmation the account is gone, and so is « J'y vais ! »: relaunched with a new profile (no reset),
///    Hellfest is not a festival I go to.
/// 3. « Se déconnecter » keeps « J'y vais ! » (the festival still says « ✓ J'y vais » when relaunched signed out)
///    and the Amis tab asks to sign in instead of listing friends.
@MainActor
final class SocialDataFlowTests: XCTestCase {
    private var app: XCUIApplication!

    // No setUp override: see FestivalsMapFlowTests (Swift 6.1 isolation).
    private func launchApp(
        reset: Bool, signedIn: Bool, going: Bool = false, tab: String = "home", openURL: String? = nil
    ) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-initialTab", tab]
            + (reset ? ["-resetDemoState", "YES"] : [])
            + (signedIn ? ["-seedSession", "apple", "-seedProfile", "clem"] : [])
            + (going ? ["-seedGoing", "hellfest"] : [])
            + (openURL.map { ["-openURL", $0] } ?? [])
        app.launch()
    }

    private func openProfil() {
        let profile = app.buttons["Profil"]
        XCTAssertTrue(profile.waitForExistence(timeout: 20), "Profil button")
        profile.tap()
    }

    private func dialogButton(_ name: String) -> XCUIElement {
        app.sheets.buttons[name].exists ? app.sheets.buttons[name] : app.buttons[name]
    }

    private func relaunch(signedIn: Bool) {
        app.terminate()
        launchApp(reset: false, signedIn: signedIn, openURL: "espritfestivalier://festival/hellfest")
    }

    func testTheDeletionAsksFirstAndSaysWhatGoes() {
        launchApp(reset: true, signedIn: true, going: true)
        openProfil()
        let delete = app.buttons["Supprimer mon compte"]
        XCTAssertTrue(delete.waitForExistence(timeout: 10), "Supprimer mon compte in Profil")
        delete.tap()

        XCTAssertTrue(app.staticTexts["Supprimer ton compte ?"].waitForExistence(timeout: 5), "confirmation title")
        for word in ["profil", "amis", "invitations", "J'y vais"] {
            let named = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", word)).firstMatch
            XCTAssertTrue(named.exists, "the confirmation text names « \(word) »")
        }
    }

    func testCancellingTheDeletionKeepsTheAccount() {
        launchApp(reset: true, signedIn: true)
        openProfil()
        app.buttons["Supprimer mon compte"].tap()
        let cancel = dialogButton("Annuler")
        XCTAssertTrue(cancel.waitForExistence(timeout: 5), "a way out")
        cancel.tap()

        XCTAssertTrue(app.staticTexts["Supprimer ton compte ?"].waitForNonExistence(timeout: 5), "dialog closed")
        XCTAssertTrue(app.buttons["Se déconnecter"].exists, "still signed in")
        XCTAssertFalse(app.buttons["Se connecter"].exists)
    }

    func testDeletingTheAccountErasesGoingAndTheProfile() {
        launchApp(reset: true, signedIn: true, going: true)
        openProfil()
        app.buttons["Supprimer mon compte"].tap()
        let confirm = dialogButton("Supprimer mon compte")
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.buttons["Se connecter"].waitForExistence(timeout: 15), "signed out after the deletion")
        XCTAssertFalse(app.buttons["Supprimer mon compte"].exists)

        // A new profile on the same folder: nothing of the account before is left, « J'y vais ! » included.
        relaunch(signedIn: true)

        XCTAssertTrue(app.buttons["J'y vais !"].waitForExistence(timeout: 20), "Hellfest: I no longer go")
        XCTAssertFalse(app.buttons["✓ J'y vais"].exists)
    }

    func testSigningOutKeepsGoingAndHidesTheFriends() {
        launchApp(reset: true, signedIn: true, going: true)
        openProfil()
        let signOut = app.buttons["Se déconnecter"]
        XCTAssertTrue(signOut.waitForExistence(timeout: 10), "Se déconnecter")
        signOut.tap()
        XCTAssertTrue(app.buttons["Se connecter"].waitForExistence(timeout: 15), "signed out")

        relaunch(signedIn: false)
        XCTAssertTrue(app.buttons["✓ J'y vais"].waitForExistence(timeout: 20), "Hellfest: I still go, signed out")
        app.buttons["Fermer"].firstMatch.tap()
        app.tabBars.buttons["Amis"].tap()

        XCTAssertTrue(app.buttons["Se connecter"].waitForExistence(timeout: 10), "the Amis tab asks to sign in")
        XCTAssertFalse(app.buttons["Léa"].exists, "no friend listed")
    }
}
