import XCTest

/// STORY-029 « Encart rédaction et À propos » (local only, mock data). Launch (DEBUG):
/// `-resetDemoState YES -hasSeenWelcome YES -initialTab home`, then the « Profil » button opens the Profile.
/// Look: a discreet card or row with a text link, plain text for « À propos »; no big button, no « Réglages » list.
/// Accessibility identifiers the Profile must set:
///   `profile.recruitment`            the insert; its text reads « Tu vis les festivals de l'intérieur ? »
///   `profile.recruitment.link`       the link to the Recrutements page (https://esprit-festivalier.fr/recrutements/),
///                                    a button or link, label « Rejoindre la rédaction »
///   `profile.about`                  the « À propos » section (its heading reads « À propos »)
///   `profile.about.editorial`        the editorial line, plain text, not empty
///   `profile.about.version`          the app version, label like « Version 0.1.0 (1) », read from the bundle
///   `profile.about.siteLink`         the link to the site (label contains « esprit-festivalier.fr »)
@MainActor
final class AboutFlowTests: XCTestCase {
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

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func scrolled(to identifier: String) -> XCUIElement {
        let target = element(identifier)
        for _ in 0..<8 where !(target.exists && target.isHittable) { app.swipeUp() }
        return target
    }

    func testTheProfileInvitesToJoinTheEditorialTeamWithALinkToRecruitment() {
        openProfile()

        let insert = scrolled(to: "profile.recruitment")
        XCTAssertTrue(insert.waitForExistence(timeout: uiWait), "the insert is in the Profile")
        XCTAssertTrue(
            app.staticTexts["Tu vis les festivals de l'intérieur ?"].exists
                || insert.label.contains("Tu vis les festivals de l'intérieur ?"),
            "the insert asks its question"
        )
        let link = scrolled(to: "profile.recruitment.link")
        XCTAssertTrue(link.exists, "the insert has a link")
        XCTAssertEqual(link.label, "Rejoindre la rédaction")
        XCTAssertTrue(link.isHittable, "the link can be tapped")
    }

    func testTheRecruitmentLinkIsNotAFullWidthButton() {
        openProfile()

        let link = scrolled(to: "profile.recruitment.link")
        XCTAssertTrue(link.exists, "the insert has a link")
        XCTAssertLessThan(link.frame.width, app.windows.firstMatch.frame.width * 0.8, "a text link, not a big CTA")
    }

    func testAboutShowsTheEditorialLineTheAppVersionAndALinkToTheSite() {
        openProfile()

        let about = scrolled(to: "profile.about")
        XCTAssertTrue(about.waitForExistence(timeout: uiWait), "« À propos » is in the Profile")
        XCTAssertTrue(app.staticTexts["À propos"].exists, "its heading reads « À propos »")
        XCTAssertFalse(scrolled(to: "profile.about.editorial").label.isEmpty, "the editorial line")
        let version = scrolled(to: "profile.about.version")
        XCTAssertTrue(version.exists, "the version")
        XCTAssertNotNil(
            version.label.range(of: #"^Version \d+\.\d+\.\d+( \(\d+\))?$"#, options: .regularExpression),
            "version and build from the bundle: \(version.label)"
        )
        let site = scrolled(to: "profile.about.siteLink")
        XCTAssertTrue(site.exists, "the link to the site")
        XCTAssertTrue(site.label.contains("esprit-festivalier.fr"), "it names the site: \(site.label)")
    }
}
