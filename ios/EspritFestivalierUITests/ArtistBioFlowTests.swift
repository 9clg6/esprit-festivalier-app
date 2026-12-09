import XCTest

/// STORY-096 « Biographie des artistes » (the site's bio under the artist's name, « Lire la suite », site link).
/// Local only, like ArtistPhotoFlowTests. Launch (DEBUG, mock data): `-resetDemoState YES -hasSeenWelcome YES
/// -initialTab home -openURL espritfestivalier://festival/hellfest`.
/// Demo data (MockArtistSource): Iron Maiden has a bio (« Iron Maiden naît à Leyton… »), Limp Bizkit has none.
/// Accessibility identifiers the artist page must set:
///   `artist.bio`          the bio text, only when the artist has one (label starts with « Iron Maiden naît à Leyton »)
///   `artist.bio.expand`   the « Lire la suite » button, label « Lire la suite »; once tapped the bio is shown in full
///                         and the button is gone or reads « Réduire »
///   `artist.siteLink`     the « Voir sur Esprit Festivalier » link (label), shown with a bio
@MainActor
final class ArtistBioFlowTests: XCTestCase {
    private var app: XCUIApplication!

    private func launchOnArtist(_ id: String) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-resetDemoState", "YES", "-hasSeenWelcome", "YES", "-initialTab", "home",
            "-openURL", "espritfestivalier://festival/hellfest"
        ]
        app.launch()
        let avatar = element("festival.artist.\(id)")
        XCTAssertTrue(avatar.waitForExistence(timeout: 20), "the lineup shows \(id)")
        for _ in 0..<5 where !avatar.isHittable { app.swipeUp() }
        avatar.tap()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    func testTheArtistPageShowsTheBioWithAWayToReadMore() {
        launchOnArtist("iron-maiden")

        let bio = element("artist.bio")
        XCTAssertTrue(bio.waitForExistence(timeout: 10), "Iron Maiden: the bio is under the name")
        XCTAssertTrue(bio.label.hasPrefix("Iron Maiden naît à Leyton"), "the site's text: \(bio.label)")
        let expand = element("artist.bio.expand")
        XCTAssertTrue(expand.exists, "a long bio is cut, with a way to read more")
        XCTAssertEqual(expand.label, "Lire la suite")

        let before = bio.label
        expand.tap()
        XCTAssertTrue(bio.label.contains("Fear of the Dark"), "the second paragraph shows once expanded")
        XCTAssertTrue(bio.label.count >= before.count)
        XCTAssertTrue(element("artist.siteLink").exists, "« Voir sur Esprit Festivalier »")
        XCTAssertEqual(element("artist.siteLink").label, "Voir sur Esprit Festivalier")
    }

    func testTheArtistPageWithoutBioShowsNothing() {
        launchOnArtist("limp-bizkit")

        XCTAssertTrue(element("artist.initials").waitForExistence(timeout: 10), "the page is loaded")
        XCTAssertFalse(element("artist.bio").exists, "no bio, nothing shown")
        XCTAssertFalse(element("artist.bio.expand").exists)
        XCTAssertFalse(element("artist.siteLink").exists)
    }
}
