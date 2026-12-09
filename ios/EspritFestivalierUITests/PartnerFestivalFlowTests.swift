import XCTest

/// STORY-094 « Festivals partenaires (données simulées) » (decided by Clément on 2026-12-09; mockups Cartes and
/// Partenaire; the gradient card with a gold border and the uppercase gold « OFFRE APPLI » label were REJECTED).
/// Local only: run on the simulator `3E7B273B-086C-4F83-B0DE-74FB72D6C86E`, not in the smoke set, not nightly yet.
/// Demo partners: Les Eurockéennes, Les Francofolies, Les Vieilles Charrues (soonest first). Hellfest is not one.
/// Launch arguments (DEBUG): `-resetDemoState YES -hasSeenWelcome YES -initialTab festivals`; the plain sheet:
/// `-openURL espritfestivalier://festival/hellfest`; a partner sheet: `…/festival/eurockeennes`.
/// Accessibility identifiers the views must set:
///   `partner.cards`            the « À la une · Partenaires » block on the Festivals screen (title « À la une »,
///                              sub-title « Partenaires »); absent without partner
///   `partner.card.<festivalId>` one card; its label contains the festival name and « Partenaire »; a button
///   `partner.demoCaption`      the demo caption under the cards (« Données de démonstration… »)
///   `festival.partner.label`   the « Partenaire » label on the partner sheet (its label is « Partenaire »)
///   `festival.partner.offer`   the offer: ONE plain row (icon, title, detail, chevron), a button when it has a link;
///                              its label contains the offer title and the detail
/// 1. The Festivals screen shows a card per partner, soonest first, none for a non-partner; the demo caption is there.
/// 2. Tapping a card opens the sheet with the « Partenaire » label and the offer row, and no « OFFRE APPLI » text.
/// 3. The plain sheet (Hellfest) has no partner label and no offer row.
@MainActor
final class PartnerFestivalFlowTests: XCTestCase {
    private var app: XCUIApplication!

    // No setUp override: see FestivalsMapFlowTests (Swift 6.1 isolation).
    private func launchApp(opening festival: String? = nil) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-resetDemoState", "YES", "-hasSeenWelcome", "YES", "-initialTab", "festivals"]
            + (festival.map { ["-openURL", "espritfestivalier://festival/\($0)"] } ?? [])
        app.launch()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    func testTheFestivalsScreenShowsOneCardPerPartnerSoonestFirstAndNoneForOthers() {
        launchApp()

        XCTAssertTrue(element("partner.cards").waitForExistence(timeout: 30), "« À la une · Partenaires »")
        let ids = ["eurockeennes", "francofolies", "vieilles-charrues"]
        let cards = ids.map { element("partner.card.\($0)") }
        for card in cards {
            XCTAssertTrue(card.exists, "card \(card.identifier)")
            XCTAssertTrue(card.label.contains("Partenaire"), "the honest label: \(card.label)")
        }
        XCTAssertTrue(cards[0].label.contains("Eurockéennes"), cards[0].label)
        XCTAssertLessThan(cards[0].frame.minX, cards[1].frame.minX, "soonest first, left to right")
        XCTAssertLessThan(cards[1].frame.minX, cards[2].frame.minX, "soonest first, left to right")
        XCTAssertFalse(element("partner.card.hellfest").exists, "Hellfest is not a partner")
        XCTAssertFalse(element("partner.card.trans-musicales").exists, "not a partner")
        XCTAssertTrue(element("partner.demoCaption").exists, "the demo data says so")
        XCTAssertTrue(element("partner.demoCaption").label.hasPrefix("Données de démonstration"))
    }

    func testTappingACardOpensThePartnerSheetWithItsLabelAndAPlainOfferRow() {
        launchApp()
        let card = element("partner.card.eurockeennes")
        XCTAssertTrue(card.waitForExistence(timeout: 30), "the Eurockéennes card")

        card.tap()

        XCTAssertTrue(element("festival.partner.label").waitForExistence(timeout: 20), "the partner sheet")
        XCTAssertEqual(element("festival.partner.label").label, "Partenaire")
        let offer = element("festival.partner.offer")
        XCTAssertTrue(offer.exists, "the offer row")
        XCTAssertFalse(offer.label.isEmpty, "title and detail are read in one label")
        XCTAssertLessThan(offer.frame.height, 90, "a plain row, not a card")
        XCTAssertFalse(app.staticTexts["OFFRE APPLI"].exists, "the rejected gold label is gone")
        XCTAssertTrue(element("festival.tile.going").exists, "the 093 tiles are still there")
    }

    func testThePlainSheetOfANonPartnerHasNoPartnerLabelNorOfferRow() {
        launchApp(opening: "hellfest")

        XCTAssertTrue(element("festival.tile.directions").waitForExistence(timeout: 30), "the 093 sheet")
        XCTAssertFalse(element("festival.partner.label").exists, "no « Partenaire » label")
        XCTAssertFalse(element("festival.partner.offer").exists, "no offer row")
    }
}
