import XCTest

/// The Festivals tab: a small map on top of the list, the full map on touch (STORY-014).
/// Launch arguments: `-hasSeenWelcome YES` skips E15, `-initialTab festivals` opens the tab.
final class FestivalsMapFlowTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-initialTab", "festivals"]
        app.launch()
    }

    private var header: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Carte des festivals, '")).firstMatch
    }

    private var carteBar: XCUIElement { app.navigationBars["Carte"] }

    private func waitUntil(_ element: XCUIElement, _ format: String, timeout: TimeInterval = 10) {
        let met = XCTNSPredicateExpectation(predicate: NSPredicate(format: format), object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [met], timeout: timeout), .completed, "\(element) never met \(format)")
    }

    /// The map settles for a moment after it opens; a tap on a moving pin misses.
    private func waitUntilStill(_ element: XCUIElement) {
        var last = element.frame
        let still = NSPredicate { _, _ in
            defer { last = element.frame }
            return element.frame == last
        }
        let done = XCTNSPredicateExpectation(predicate: still, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [done], timeout: 10), .completed, "pin never stopped moving")
    }

    private func openFullMap() {
        XCTAssertTrue(header.waitForExistence(timeout: 15), "map header reachable as a button")
        header.tap()
        XCTAssertTrue(carteBar.waitForExistence(timeout: 5), "Carte navigation bar after tapping the header")
    }

    /// A festival pin that no other pin or cluster overlaps (a tap would hit the neighbour), zooming into a
    /// cluster first when there is none.
    private func singlePin() -> XCUIElement? {
        let zoom = "touche pour zoomer"
        let marks = app.descendants(matching: .any).matching(NSPredicate(
            format: "(label MATCHES '.+, .*[0-9].*' AND NOT label BEGINSWITH 'Carte') OR label CONTAINS %@", zoom
        ))
        for _ in 0..<5 {
            // A marker also exposes its glyph (30 x 30, label repeated): only the marker itself (35 high) or a cluster.
            let all = marks.allElementsBoundByIndex.filter {
                $0.isHittable && ($0.label.contains(zoom) || ($0.frame.height > 32 && $0.frame.width < 90))
            }
            let alone = all.first { pin in
                !pin.label.contains(zoom)
                    && !all.contains { $0 != pin && $0.frame.insetBy(dx: -4, dy: -4).intersects(pin.frame) }
            }
            if let alone { return alone }
            guard let cluster = all.first(where: { $0.label.contains(zoom) }) else { return nil }
            cluster.tap()
            _ = marks.firstMatch.waitForExistence(timeout: 3)
        }
        return nil
    }

    /// Picks a pin and returns its festival name and the preview card that appears.
    private func selectPin() -> (name: String, card: XCUIElement) {
        guard let pin = singlePin() else { XCTFail("no festival pin reachable on the map"); fatalError() }
        let name = pin.label.components(separatedBy: ", ").first ?? ""
        waitUntilStill(pin)
        // The marker's pin head is its upper part: the centre of its frame is the tip and misses.
        pin.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap()
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ", ")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "preview of \(name) after selecting its pin")
        return (name, card)
    }

    func testTheMapHeaderIsAButtonWithItsLabel() {
        XCTAssertTrue(header.waitForExistence(timeout: 15), "button labelled « Carte des festivals, N festivals »")
        XCTAssertTrue(header.isHittable)
    }

    func testSwipingUpFromTheHeaderScrollsTheList() {
        // Any element type: this spec is about scrolling, not about the header being a button.
        let mapHeader = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Carte des festivals, '")).firstMatch
        XCTAssertTrue(mapHeader.waitForExistence(timeout: 15), "map header on screen")
        let before = mapHeader.frame.minY
        mapHeader.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
        let scrolled = NSPredicate { _, _ in mapHeader.frame.minY < before - 20 }
        let moved = XCTNSPredicateExpectation(predicate: scrolled, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [moved], timeout: 5), .completed, "list scrolled from the header")
    }

    func testTappingTheHeaderOpensTheFullMap() {
        openFullMap()
    }

    func testAPinCanBeSelectedAndShowsItsPreview() {
        openFullMap()
        _ = selectPin()
    }

    func testTappingThePreviewOpensTheFestivalSheet() {
        openFullMap()
        let (name, card) = selectPin()
        card.tap()
        waitUntil(carteBar, "exists == false", timeout: 5)
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5), "fiche titled \(name)")
    }

    func testBackGoesToTheMapThenToTheList() {
        openFullMap()
        let (_, card) = selectPin()
        card.tap()
        XCTAssertTrue(app.navigationBars.buttons.firstMatch.waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(carteBar.waitForExistence(timeout: 5), "Back from the fiche returns to « Carte »")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(header.waitForExistence(timeout: 5), "Back from « Carte » returns to the list with the header")
        waitUntil(header, "isHittable == true", timeout: 5)
    }
}
