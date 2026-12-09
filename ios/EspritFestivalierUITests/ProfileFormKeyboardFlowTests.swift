import XCTest

/// E22 « Mon profil » (STORY-072), bug found 2026-12-09: while a field is focused, the software keyboard
/// covers « Créer mon profil », so the user cannot submit without closing the keyboard first.
/// Needs the software keyboard: simulator hardware keyboard off (`defaults write com.apple.iphonesimulator
/// ConnectHardwareKeyboard -bool false`, or I/O > Keyboard > Connect Hardware Keyboard unticked).
@MainActor
final class ProfileFormKeyboardFlowTests: XCTestCase {
    func testSubmitButtonStaysReachableWhileTheKeyboardIsShown() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetDemoState", "YES", "-hasSeenWelcome", "YES", "-initialTab", "friends", "-seedSession", "apple"
        ]
        app.launch()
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
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: uiWait), "the keyboard is shown (hardware keyboard off)")
        // A fresh simulator shows a first-use keyboard tip over the keyboard: dismiss it, it is not the bug.
        let tip = app.buttons["Continue"]
        if tip.waitForExistence(timeout: 2) { tip.tap() }
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "profile-form-keyboard"
        shot.lifetime = .keepAlways
        add(shot)

        // The Amis screen's button stays in the tree behind the sheet, covered: the form's is the hittable one.
        let submit = app.buttons.matching(identifier: "Créer mon profil")
            .allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertNotNil(submit, "the form's « Créer mon profil » can be tapped while the keyboard is shown")
    }
}
