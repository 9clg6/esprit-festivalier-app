import XCTest

/// STORY-095 « Photos d'artistes » (Wikimedia Commons photos, credit shown, initials when there is no photo).
/// Local only, like FestivalSheetFlowTests. Launch (DEBUG, mock data): `-resetDemoState YES -hasSeenWelcome YES
/// -initialTab home -openURL espritfestivalier://festival/hellfest`.
/// Demo data (MockArtistSource): Iron Maiden has a photo (credit as the site writes it:
/// « Photo : Anne Varak · CC BY 2.0 · Wikimedia Commons »); Limp Bizkit has none. Both are in Hellfest's lineup.
/// Accessibility identifiers the views must set (`<id>` is the artist id, e.g. `iron-maiden`):
///   `festival.artist.<id>`            the lineup avatar as a whole (opens the artist page; label = name)
///   `festival.artist.photo.<id>`      the avatar's image, only when the artist has a photo
///   `festival.artist.initials.<id>`   the avatar's initials, only when there is no photo
///   `artist.photo`                    the big photo of the artist page, only with a photo
///   `artist.photoCredit`              the credit under it, label = the site's credit text, visible (links to Commons)
///   `artist.initials`                 the big initials of the artist page, only without photo
/// The avatar's children must stay reachable by XCUITest (e.g. `.accessibilityElement(children: .contain)`).
@MainActor
final class ArtistPhotoFlowTests: XCTestCase {
    private var app: XCUIApplication!

    // No setUp override: see FestivalsMapFlowTests (Swift 6.1 isolation).
    private func launchOnHellfest() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-resetDemoState", "YES", "-hasSeenWelcome", "YES", "-initialTab", "home",
            "-openURL", "espritfestivalier://festival/hellfest"
        ]
        app.launch()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func openArtist(_ id: String) {
        let avatar = element("festival.artist.\(id)")
        XCTAssertTrue(avatar.waitForExistence(timeout: 20), "the lineup shows \(id)")
        for _ in 0..<5 where !avatar.isHittable { app.swipeUp() }
        avatar.tap()
    }

    func testTheLineupShowsThePhotoOfAnArtistThatHasOne() {
        launchOnHellfest()

        XCTAssertTrue(element("festival.artist.iron-maiden").waitForExistence(timeout: 20))
        XCTAssertTrue(element("festival.artist.photo.iron-maiden").exists, "Iron Maiden: the photo")
        XCTAssertFalse(element("festival.artist.initials.iron-maiden").exists, "no initials over a photo")
    }

    func testTheLineupKeepsTheInitialsOfAnArtistWithoutPhoto() {
        launchOnHellfest()

        XCTAssertTrue(element("festival.artist.limp-bizkit").waitForExistence(timeout: 20))
        XCTAssertTrue(element("festival.artist.initials.limp-bizkit").exists, "Limp Bizkit: the initials")
        XCTAssertFalse(element("festival.artist.photo.limp-bizkit").exists)
    }

    func testTheArtistPageShowsThePhotoAndItsCredit() {
        launchOnHellfest()
        openArtist("iron-maiden")

        let photo = element("artist.photo")
        XCTAssertTrue(photo.waitForExistence(timeout: 10), "the artist page shows the photo")
        let credit = element("artist.photoCredit")
        XCTAssertTrue(credit.exists, "the credit is on screen with the photo")
        XCTAssertEqual(credit.label, "Photo : Anne Varak · CC BY 2.0 · Wikimedia Commons")
        XCTAssertTrue(credit.isHittable, "the credit is visible, not clipped or hidden behind the photo")
        XCTAssertFalse(element("artist.initials").exists, "no initials over a photo")
    }

    func testTheArtistPageWithoutPhotoShowsInitialsAndNoCredit() {
        launchOnHellfest()
        openArtist("limp-bizkit")

        XCTAssertTrue(element("artist.initials").waitForExistence(timeout: 10), "the initials stay")
        XCTAssertFalse(element("artist.photo").exists)
        XCTAssertFalse(element("artist.photoCredit").exists, "no photo, no credit")
    }
}
