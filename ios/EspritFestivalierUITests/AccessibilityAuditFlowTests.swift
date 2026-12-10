import XCTest

/// STORY-031 « Accessibilité et finitions »: `performAccessibilityAudit()` finds no issue on E2 (list and map), E5, E6
/// and E9, at the default text size and at AX3 (no clipped text). Local and nightly only, not in the smoke set.
@MainActor
final class AccessibilityAuditFlowTests: XCTestCase {
    private var app: XCUIApplication!

    // No setUp override: see FestivalsMapFlowTests (Swift 6.1 isolation).
    private func launchApp(tab: String, ax3: Bool, openURL: Bool = false) {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-resetDemoState", "YES", "-hasSeenWelcome", "YES", "-initialTab", tab,
                               "-notificationStatus", "denied"]
        if openURL { app.launchArguments += ["-openURL", "espritfestivalier://festival/hellfest"] }
        if ax3 {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityExtraLarge"
            ]
        }
        app.launch()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func audit(ax3: Bool, onMap: Bool = false) throws {
        let types: XCUIAccessibilityAuditType = ax3 ? [.textClipped, .dynamicType] : .all
        try app.performAccessibilityAudit(for: types) { issue in
            // Keeps the element in the log so the fix list names it; returning false still fails the test.
            let who = issue.element.map { "\($0.elementType.rawValue) '\($0.label)' \($0.identifier)" } ?? "no element"
            NSLog("A11Y-ISSUE [\(issue.auditType.rawValue)] \(issue.compactDescription) | \(who)")
            // MapKit owns its legal link (81x11 pt, no public API to resize it).
            if onMap, issue.auditType == .hitRegion, issue.element?.label == "Mentions légales" { return true }
            // MapKit owns its baked-in place labels: « Potentially inaccessible text », no element.
            if onMap, issue.auditType == .elementDetection, issue.element == nil { return true }
            return false
        }
    }

    private func openFestivalSheet() {
        XCTAssertTrue(element("festival.timetable.seeAll").waitForExistence(timeout: uiWait), "E5 opens")
    }

    private func openTimetable() {
        openFestivalSheet()
        let seeAll = element("festival.timetable.seeAll")
        for _ in 0..<8 where !seeAll.isHittable { app.swipeUp() }
        seeAll.tap()
        XCTAssertTrue(element("timetable.day.0").waitForExistence(timeout: uiWait), "E6 opens")
    }

    private func openFullMap() {
        let header = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Carte des festivals, '")).firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: uiWait), "E2 header")
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: header)
        _ = XCTWaiter().wait(for: [hittable], timeout: uiWait)
        header.tap()
        XCTAssertTrue(app.navigationBars["Carte"].waitForExistence(timeout: uiWait), "the full map opens")
    }

    private func openMine() {
        XCTAssertTrue(app.navigationBars["Mes festivals"].waitForExistence(timeout: uiWait), "E9 opens")
    }

    func testFestivalsListPassesTheAudit() throws {
        launchApp(tab: "festivals", ax3: false)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Carte des festivals, '"))
            .firstMatch.waitForExistence(timeout: uiWait))
        try audit(ax3: false)
    }

    func testFestivalsListHasNoClippedTextAtAX3() throws {
        launchApp(tab: "festivals", ax3: true)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Carte des festivals, '"))
            .firstMatch.waitForExistence(timeout: uiWait))
        try audit(ax3: true)
    }

    func testFestivalsMapPassesTheAudit() throws {
        launchApp(tab: "festivals", ax3: false)
        openFullMap()
        try audit(ax3: false, onMap: true)
    }

    func testFestivalsMapHasNoClippedTextAtAX3() throws {
        launchApp(tab: "festivals", ax3: true)
        openFullMap()
        try audit(ax3: true, onMap: true)
    }

    func testFestivalSheetPassesTheAudit() throws {
        launchApp(tab: "home", ax3: false, openURL: true)
        openFestivalSheet()
        try audit(ax3: false)
    }

    func testFestivalSheetHasNoClippedTextAtAX3() throws {
        launchApp(tab: "home", ax3: true, openURL: true)
        openFestivalSheet()
        try audit(ax3: true)
    }

    func testTimetablePassesTheAudit() throws {
        launchApp(tab: "home", ax3: false, openURL: true)
        openTimetable()
        try audit(ax3: false)
    }

    func testTimetableHasNoClippedTextAtAX3() throws {
        launchApp(tab: "home", ax3: true, openURL: true)
        openTimetable()
        try audit(ax3: true)
    }

    func testMyFestivalsPassesTheAudit() throws {
        launchApp(tab: "mine", ax3: false)
        openMine()
        try audit(ax3: false)
    }

    func testMyFestivalsHasNoClippedTextAtAX3() throws {
        launchApp(tab: "mine", ax3: true)
        openMine()
        try audit(ax3: true)
    }
}
