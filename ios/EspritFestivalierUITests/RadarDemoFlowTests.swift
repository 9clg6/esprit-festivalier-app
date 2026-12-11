import XCTest

/// STORY-089 « Radar de potes », demo mode (docs/radar-de-potes-cadrage-2026-12-09.md §3, §6; FR-049).
/// Not in the CI smoke list (nightly full suite); written, not run: the screen does not exist yet.
/// Launch arguments (DEBUG): `-resetDemoState YES -hasSeenWelcome YES -initialTab home -seedSession apple
/// -seedProfile clem`, `-seedGoing hellfest` (« J'y vais ! »),
/// `-openURL espritfestivalier://festival/hellfest` (E5).
/// Accessibility identifiers the view must set:
///   `festival.radar`     the E5 entry to the Radar, next to `festival.whoGoes`, only when I go to the festival
///   `radar.friend.<n>`   the n-th friend row from 0, sorted by proximity; ONE accessibility element per row, whose
///                        label is spoken as « Léa, tout près, plus chaud »
///                        or « Karim, hors de portée, vu il y a 4 min »
///   `radar.demoCaption`  the `DemoCaption` « Données de démonstration : ces amis sont simulés. »
/// The pushed screen is titled « Radar ». The demo shows my real friends only (3 or more); one is out of range.
/// 1. Going to Hellfest: E5 offers the Radar; tapping it opens the screen, with the demo mention.
/// 2. Each friend row announces a level (never meters); the first row is the closest.
/// 3. An out-of-range friend says « vu il y a ».
/// 4. Not going: E5 has no Radar entry.
@MainActor
final class RadarDemoFlowTests: XCTestCase {
    private var app: XCUIApplication!

    // No setUp override: see FestivalsMapFlowTests (Swift 6.1 isolation).
    private func launchApp(going: Bool) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            "-resetDemoState", "YES", "-hasSeenWelcome", "YES", "-initialTab", "home",
            "-seedSession", "apple", "-seedProfile", "clem",
            "-openURL", "espritfestivalier://festival/hellfest"
        ] + (going ? ["-seedGoing", "hellfest"] : [])
        app.launch()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func openRadar() {
        launchApp(going: true)
        let entry = element("festival.radar")
        XCTAssertTrue(entry.waitForExistence(timeout: uiWait), "E5 offers the Radar when I go")
        entry.tap()
        XCTAssertTrue(app.navigationBars["Radar"].waitForExistence(timeout: uiWait), "the Radar screen")
    }

    private let levels = ["tout près", "proche", "dans le coin", "hors de portée"]

    func testTheRadarOpensFromTheFestivalIGoToAndSaysItIsDemoData() {
        openRadar()
        let caption = element("radar.demoCaption")
        XCTAssertTrue(caption.waitForExistence(timeout: uiWait), "the demo mention")
        XCTAssertTrue(caption.label.contains("Données de démonstration"), "got \(caption.label)")
        XCTAssertTrue(element("radar.friend.0").exists, "at least one friend is listed")
    }

    func testEachFriendAnnouncesALevelAndNeverMeters() {
        openRadar()
        let first = element("radar.friend.0")
        XCTAssertTrue(first.waitForExistence(timeout: uiWait))
        var seen = 0
        while case let row = element("radar.friend.\(seen)"), row.exists {
            let label = row.label.lowercased()
            XCTAssertTrue(
                levels.contains { label.contains($0) },
                "row \(seen) announces a level, got « \(row.label) »"
            )
            XCTAssertFalse(label.contains(" m,") || label.hasSuffix(" m") || label.contains("mètre"), "no meters")
            seen += 1
        }
        XCTAssertGreaterThanOrEqual(seen, 3, "the demo shows my friends, 3 at least")
        XCTAssertFalse(first.label.lowercased().contains("hors de portée"), "sorted by proximity: the closest first")
    }

    func testAnOutOfRangeFriendSaysWhenTheyWereLastSeen() {
        openRadar()
        XCTAssertTrue(element("radar.friend.0").waitForExistence(timeout: uiWait))
        let far = app.descendants(matching: .any)
            .matching(NSPredicate(
                format: "identifier BEGINSWITH 'radar.friend.' AND label CONTAINS[c] 'hors de portée'"
            ))
            .firstMatch
        XCTAssertTrue(far.exists, "the demo has a friend out of range")
        XCTAssertTrue(far.label.contains("vu il y a") || far.label.contains("vu à l'instant"), "got « \(far.label) »")
    }

    func testTheFestivalIDoNotGoToHasNoRadar() {
        launchApp(going: false)
        XCTAssertTrue(
            element("festival.whoGoes").waitForExistence(timeout: uiWait)
                || element("festival.tile.going").waitForExistence(timeout: uiWait)
        )
        XCTAssertFalse(element("festival.radar").exists, "no Radar without « J'y vais »")
    }
}
