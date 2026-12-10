import XCTest

/// STORY-101 « Écouter sur… » (links to Apple Music, Spotify, Deezer on the artist page).
/// Local only, not in the CI smoke list. No tap on the links (they leave the app). Launch (DEBUG, mock data):
/// `-resetDemoState YES -hasSeenWelcome YES -initialTab home -openURL espritfestivalier://festival/hellfest`.
/// Accessibility identifiers the artist page must set (discreet links, not big buttons, 44 pt targets):
///   `artist.listen.appleMusic`  label « Écouter Iron Maiden sur Apple Music »
///   `artist.listen.spotify`     label « Écouter Iron Maiden sur Spotify »
///   `artist.listen.deezer`      label « Écouter Iron Maiden sur Deezer »
@MainActor
final class ListenOnFlowTests: XCTestCase {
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

    func testTheArtistPageOffersTheThreeListeningLinks() {
        launchOnArtist("iron-maiden")

        XCTAssertTrue(element("artist.listen.appleMusic").waitForExistence(timeout: 10), "the page is loaded")
        for (key, service) in [("appleMusic", "Apple Music"), ("spotify", "Spotify"), ("deezer", "Deezer")] {
            let link = element("artist.listen.\(key)")
            for _ in 0..<5 where !link.exists || !link.isHittable { app.swipeUp() }
            XCTAssertTrue(link.exists, "the \(service) link is on the page")
            XCTAssertEqual(link.label, "Écouter Iron Maiden sur \(service)")
            XCTAssertGreaterThanOrEqual(link.frame.height, 44, "\(service): 44 pt target")
            XCTAssertGreaterThanOrEqual(link.frame.width, 44, "\(service): 44 pt target")
        }
    }

    func testTheLabelUsesTheNameOfTheOpenedArtist() {
        launchOnArtist("limp-bizkit")

        let link = element("artist.listen.spotify")
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        XCTAssertEqual(link.label, "Écouter Limp Bizkit sur Spotify")
    }
}
