import XCTest

@MainActor private final class LastFrame {
    var frame: CGRect
    init(_ frame: CGRect) { self.frame = frame }
}

/// The Festivals tab: a small map on top of the list, the full map on touch (STORY-014).
/// Launch arguments: `-hasSeenWelcome YES` skips E15, `-initialTab festivals` opens the tab.
@MainActor
final class FestivalsMapFlowTests: XCTestCase {
    var app: XCUIApplication!

    // No setUp override: an isolated override of the nonisolated XCTestCase.setUp needs an isolation crossing
    // that Swift 6.1 rejects. Each test starts with this main-actor helper instead.
    func launchApp(extra: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-resetDemoState", "YES", "-hasSeenWelcome", "YES", "-initialTab", "festivals"] + extra
        app.launch()
    }

    var header: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Carte des festivals, '")).firstMatch
    }

    var carteBar: XCUIElement { app.navigationBars["Carte"] }

    func waitUntil(_ element: XCUIElement, _ format: String, timeout: TimeInterval = uiWait) {
        let met = XCTNSPredicateExpectation(predicate: NSPredicate(format: format), object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [met], timeout: timeout), .completed, "\(element) never met \(format)")
    }

    /// The map settles for a moment after it opens; a tap on a moving pin misses.
    func waitUntilStill(_ element: XCUIElement) {
        let last = LastFrame(element.frame)
        // XCTest evaluates the predicate on the main thread; the check below makes that a runtime guarantee.
        let still = NSPredicate { _, _ in
            MainActor.assumeIsolated {
                defer { last.frame = element.frame }
                return element.frame == last.frame
            }
        }
        let done = XCTNSPredicateExpectation(predicate: still, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [done], timeout: uiWait), .completed, "pin never stopped moving")
    }

    func openFullMap() {
        XCTAssertTrue(header.waitForExistence(timeout: uiWait), "map header reachable as a button")
        // CI log (run 47369332211): in the failing runs XCTest had to "scroll element to visible" and computed hit
        // point {-1, -1} (header not yet on screen, list still laying out), so the tap landed nowhere. Tap a header
        // that is hittable and no longer moving.
        waitUntil(header, "isHittable == true", timeout: uiWait)
        waitUntilStill(header)
        header.tap()
        XCTAssertTrue(carteBar.waitForExistence(timeout: uiWait), "Carte navigation bar after tapping the header")
    }

    /// A festival pin that no other pin or cluster overlaps (a tap would hit the neighbour), zooming into a
    /// cluster first when there is none.
    private func singlePin() -> XCUIElement? {
        let zoom = "touche pour zoomer"
        let marks = app.descendants(matching: .any).matching(NSPredicate(
            format: "(label MATCHES '.+, .*[0-9].*' AND NOT label BEGINSWITH 'Carte') OR label CONTAINS %@", zoom
        ))
        for _ in 0..<5 {
            // MapKit labels (VKPointFeature) repeat the pins; each marker is also exposed twice, same label.
            var seen = Set<String>()
            let all = marks.allElementsBoundByIndex.filter {
                $0.isHittable && $0.identifier != "VKPointFeature" && seen.insert($0.label).inserted
            }
            let alone = all.first { pin in
                !pin.label.contains(zoom)
                    && !all.contains { $0 != pin && $0.frame.insetBy(dx: -4, dy: -4).intersects(pin.frame) }
            }
            if let alone { return alone }
            guard let cluster = all.first(where: { $0.label.contains(zoom) }) else { return nil }
            cluster.tap()
            _ = marks.firstMatch.waitForExistence(timeout: uiWait)
        }
        return nil
    }

    /// Picks a pin and returns its festival name and the preview card that appears.
    /// The map can still be settling clusters when a tap lands, so a missed tap is retried on a fresh pin.
    private func selectPin() -> (name: String, card: XCUIElement) {
        var name = ""
        for _ in 1...3 {
            guard let pin = singlePin() else { XCTFail("no festival pin reachable on the map"); fatalError() }
            name = pin.label.components(separatedBy: ", ").first ?? ""
            waitUntilStill(pin)
            // The marker's pin head is its upper part: the centre of its frame is the tip and misses.
            pin.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap()
            let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ", ")).firstMatch
            if card.waitForExistence(timeout: 15) {
                // CI log (run 47393860898): the card existed but was tapped while it was still appearing; the
                // tap did nothing and « Carte » stayed. Hand it back hittable and no longer moving.
                waitUntil(card, "isHittable == true", timeout: uiWait)
                waitUntilStill(card)
                return (name, card)
            }
        }
        XCTFail("no preview after selecting the pin of \(name)")
        fatalError()
    }

    func testTheMapHeaderIsAButtonWithItsLabel() {
        launchApp()
        XCTAssertTrue(header.waitForExistence(timeout: uiWait), "button labelled « Carte des festivals, N festivals »")
        XCTAssertTrue(header.isHittable)
    }

    func testSwipingUpFromTheHeaderScrollsTheList() {
        launchApp()
        // Any element type: this spec is about scrolling, not about the header being a button.
        let mapHeader = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Carte des festivals, '")).firstMatch
        XCTAssertTrue(mapHeader.waitForExistence(timeout: uiWait), "map header on screen")
        // On a slow runner the list is still laying out when the header first exists; a swipe then reads a moving
        // `before` (or lands on content that is being replaced). Start from a settled header.
        waitUntilStill(mapHeader)
        let before = mapHeader.frame.minY
        mapHeader.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
        let scrolled = NSPredicate { _, _ in MainActor.assumeIsolated { mapHeader.frame.minY < before - 20 } }
        let moved = XCTNSPredicateExpectation(predicate: scrolled, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [moved], timeout: uiWait), .completed, "list scrolled from the header")
    }

    func testTappingTheHeaderOpensTheFullMap() {
        launchApp()
        openFullMap()
    }

    func testAPinCanBeSelectedAndShowsItsPreview() {
        launchApp()
        openFullMap()
        _ = selectPin()
    }

    func testTappingThePreviewOpensTheFestivalSheet() {
        launchApp()
        openFullMap()
        let (name, card) = selectPin()
        card.tap()
        waitUntil(carteBar, "exists == false", timeout: uiWait)
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: uiWait), "fiche titled \(name)")
    }

    func testBackGoesToTheMapThenToTheList() {
        launchApp()
        openFullMap()
        let (_, card) = selectPin()
        card.tap()
        // The fiche hides the navigation bar over its hero: its back button is a round glass « Retour ».
        let ficheBack = app.buttons["Retour"]
        XCTAssertTrue(ficheBack.waitForExistence(timeout: uiWait))
        waitUntil(ficheBack, "isHittable == true", timeout: uiWait)
        ficheBack.tap()
        XCTAssertTrue(carteBar.waitForExistence(timeout: uiWait), "Back from the fiche returns to « Carte »")
        let mapBack = app.navigationBars.buttons.firstMatch
        waitUntil(mapBack, "isHittable == true", timeout: uiWait)
        mapBack.tap()
        XCTAssertTrue(header.waitForExistence(timeout: uiWait),
                      "Back from « Carte » returns to the list with the header")
        waitUntil(header, "isHittable == true", timeout: uiWait)
    }

    /// TestFlight feedback 2026-12-10: the full map has no filters. It shows the same chips as the list.
    func testTheFullMapShowsTheFilterChips() {
        launchApp()
        openFullMap()
        XCTAssertTrue(app.buttons["Filtres"].waitForExistence(timeout: uiWait), "« Filtres » chip on the full map")
        XCTAssertTrue(app.buttons["Ce week-end"].exists, "« Ce week-end » chip on the full map")
    }

    func testTheFilterSheetOpensFromTheFullMap() {
        launchApp()
        openFullMap()
        let filters = app.buttons["Filtres"]
        XCTAssertTrue(filters.waitForExistence(timeout: uiWait), "« Filtres » chip on the full map")
        waitUntil(filters, "isHittable == true", timeout: uiWait)
        filters.tap()
        XCTAssertTrue(app.navigationBars["Filtres"].waitForExistence(timeout: uiWait), "filter sheet over the map")
    }
}

// TestFlight feedback 2026-12-10, round 2.
// Assumed by these specs (the worker adds them):
// - the button « Recentrer sur ma position » (label unchanged) is always on the full map;
// - launch argument `-colocatedFestivals YES` (debug builds) adds two upcoming festivals at identical coordinates,
//   far from the five bundled ones, so that they form their own cluster;
// - the cluster tap opens a sheet whose navigation bar is titled « Festivals ici » and lists name + dates per row.
extension FestivalsMapFlowTests {
    func testTheCenterOnMeButtonIsOnTheFullMapBeforeLocationIsKnown() {
        launchApp()
        openFullMap()
        XCTAssertTrue(app.buttons["Recentrer sur ma position"].waitForExistence(timeout: uiWait),
                      "centre button visible although location is not authorized")
    }

    func testTappingTheClusterOfCoLocatedFestivalsOpensTheirList() {
        launchApp(extra: ["-colocatedFestivals", "YES"])
        openFullMap()
        let cluster = app.descendants(matching: .any).matching(NSPredicate(
            format: "label BEGINSWITH '2 festivals' AND label CONTAINS 'touche pour zoomer'")).firstMatch
        XCTAssertTrue(cluster.waitForExistence(timeout: uiWait), "cluster of the two co-located festivals")
        waitUntilStill(cluster)
        cluster.tap()
        XCTAssertTrue(app.navigationBars["Festivals ici"].waitForExistence(timeout: uiWait),
                      "list sheet instead of a zoom")
        // A SwiftUI sheet is not an XCUIElementTypeSheet: look for the rows from the app.
        for name in ["Ajaccio Sound", "Ajaccio Jazz"] {
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: uiWait), "tappable row for \(name)")
        }
    }
}
