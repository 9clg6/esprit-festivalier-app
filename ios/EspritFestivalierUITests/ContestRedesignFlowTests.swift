import XCTest

/// Contest redesign (Clément, TestFlight 2026-12-11: « la card de concours quand présente doit avoir une place
/// prédominante dans l'interface, l'écran du concours doit être plus riche »). Written, not run: e2e run nightly,
/// NOT in the PR smoke set. Demo contest `vieilles-charrues-pass`, ends 2027-06-30, result 2027-07-02.
/// `-fakeNow 2027-06-18T09:00:00+02:00` makes the countdown « Plus que 12 jours ».
/// Accessibility identifiers (new):
///   Home        `home.contestHero`   ONE button, the FIRST block of Home, above the article hero (« À la une »),
///                                    full width; its label holds the prize title, the festival name, the countdown
///                                    and the state (« Participer », or « Tu participes » once joined).
///               absent when no contest is open.
///   Festival E5 `festival.contest`   same id as before, now a prominent card (prize, countdown, state), visible
///                                    without scrolling.
///   Contest     `contest.header`     full-bleed prize image header, full screen width, label names the festival
///               `contest.countdown`  « Plus que 12 jours »
///               `contest.prize.details` the prize description (not empty)
///               `contest.howTo`      « Comment participer », steps `contest.howTo.step.1` … 2 or 3 steps, no 4th
///               `contest.gains`      « Ce que tu gagnes »; items `contest.gain.0`, `contest.gain.1`, …
///               `contest.drawDate`   label contains the draw day « 2 juillet »
///               `contest.rulesToggle` button « Lire le règlement »; `contest.rules` is NOT shown until it is tapped
///               `contest.partner`    « Partenaire » mention
///               `contest.demoCaption` kept; `contest.participate` stays a compact button (not a giant CTA).
@MainActor
final class ContestRedesignFlowTests: XCTestCase {
    private var app: XCUIApplication!
    private let twelveDaysLeft = "2027-06-18T09:00:00+02:00"

    // No setUp override: see FestivalsMapFlowTests (Swift 6.1 isolation).
    private func launchApp(
        signedIn: Bool = false, now: String? = nil, reset: Bool = true, opening festival: String? = nil
    ) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-hasSeenWelcome", "YES", "-initialTab", "home"]
            + (reset ? ["-resetDemoState", "YES"] : [])
            + (signedIn ? ["-seedSession", "apple", "-seedProfile", "clem"] : [])
            + (now.map { ["-fakeNow", $0] } ?? [])
            + (festival.map { ["-openURL", "espritfestivalier://festival/\($0)"] } ?? [])
        app.launch()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func openContestFromHome(signedIn: Bool = false, now: String? = nil) {
        launchApp(signedIn: signedIn, now: now)
        let hero = element("home.contestHero")
        XCTAssertTrue(hero.waitForExistence(timeout: uiWait), "the contest hero on Home")
        hero.tap()
        XCTAssertTrue(element("contest.prize.title").waitForExistence(timeout: uiWait), "the contest screen")
    }

    // MARK: Home

    func testTheContestHeroIsTheFirstBlockOfHomeAndFullWidth() {
        launchApp(now: twelveDaysLeft)
        let hero = element("home.contestHero")
        XCTAssertTrue(hero.waitForExistence(timeout: uiWait), "the contest hero on Home")
        XCTAssertTrue(hero.frame.height > 200, "a large card, not a row: \(hero.frame.height)")
        XCTAssertTrue(hero.frame.width >= app.frame.width - 40, "full width: \(hero.frame.width)")
        XCTAssertTrue(hero.frame.minY < app.frame.height * 0.4, "at the top of Home: \(hero.frame.minY)")
        let featured = element("home.featured")
        if featured.exists { XCTAssertTrue(hero.frame.minY < featured.frame.minY, "above « À la une »") }
    }

    func testTheContestHeroShowsPrizeFestivalCountdownAndState() {
        launchApp(now: twelveDaysLeft)
        let hero = element("home.contestHero")
        XCTAssertTrue(hero.waitForExistence(timeout: uiWait))
        XCTAssertTrue(hero.label.contains("2 pass"), hero.label)
        XCTAssertTrue(hero.label.contains("Les Vieilles Charrues"), hero.label)
        XCTAssertTrue(hero.label.contains("Plus que 12 jours"), hero.label)
        XCTAssertTrue(hero.label.contains("Participer"), hero.label)
        XCTAssertFalse(hero.label.contains("Tu participes"), hero.label)
    }

    func testTheContestHeroSaysTheLastDay() {
        launchApp(now: "2027-06-30T10:00:00+02:00")
        XCTAssertTrue(element("home.contestHero").waitForExistence(timeout: uiWait))
        XCTAssertTrue(element("home.contestHero").label.contains("Dernier jour"), element("home.contestHero").label)
    }

    func testTheContestHeroSaysOneDayLeft() {
        launchApp(now: "2027-06-29T10:00:00+02:00")
        XCTAssertTrue(element("home.contestHero").waitForExistence(timeout: uiWait))
        XCTAssertTrue(element("home.contestHero").label.contains("Plus que 1 jour"), element("home.contestHero").label)
    }

    func testTheContestHeroSaysYouAreParticipatingAfterJoining() {
        openContestFromHome(signedIn: true, now: twelveDaysLeft)
        app.buttons["Participer"].tap()
        XCTAssertTrue(element("contest.status").waitForExistence(timeout: uiWait), "joined")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let hero = element("home.contestHero")
        XCTAssertTrue(hero.waitForExistence(timeout: uiWait), "back on Home")
        XCTAssertTrue(hero.label.contains("Tu participes"), hero.label)
    }

    func testNoContestHeroOnHomeOnceTheContestIsOver() {
        launchApp(now: "2027-07-20T12:00:00+02:00")
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: uiWait), "Home is up")
        XCTAssertFalse(element("home.contestHero").exists, "no open contest, no hero")
    }

    // MARK: Festival sheet (E5)

    func testTheFestivalSheetShowsAProminentContestCardNearTheTop() {
        launchApp(now: twelveDaysLeft, opening: "vieilles-charrues")
        let card = element("festival.contest")
        XCTAssertTrue(card.waitForExistence(timeout: uiWait), "the contest card on the sheet")
        XCTAssertTrue(card.isHittable, "visible without scrolling")
        XCTAssertTrue(card.frame.height > 100, "a card, not a 52 pt row: \(card.frame.height)")
        XCTAssertTrue(card.label.contains("2 pass"), card.label)
        XCTAssertTrue(card.label.contains("Plus que 12 jours"), card.label)
        XCTAssertTrue(card.label.contains("Participer"), card.label)
    }

    // MARK: Contest screen

    func testTheContestScreenHasAFullBleedHeaderNamingTheFestivalAndACountdown() {
        openContestFromHome(now: twelveDaysLeft)
        let header = element("contest.header")
        XCTAssertTrue(header.exists, "the prize header")
        XCTAssertEqual(header.frame.width, app.frame.width, accuracy: 1, "full-bleed")
        XCTAssertTrue(header.label.contains("Les Vieilles Charrues"), header.label)
        XCTAssertEqual(element("contest.countdown").label, "Plus que 12 jours")
    }

    func testTheContestScreenDescribesThePrizeAndWhatYouWin() {
        openContestFromHome(now: twelveDaysLeft)
        XCTAssertFalse(element("contest.prize.details").label.isEmpty, "the prize description")
        scrollTo("contest.gains")
        XCTAssertTrue(element("contest.gains").exists, "« Ce que tu gagnes »")
        XCTAssertTrue(app.staticTexts["Ce que tu gagnes"].exists, "its heading")
        XCTAssertTrue(element("contest.gain.0").exists, "a first gain")
        XCTAssertTrue(element("contest.gain.1").exists, "a second gain")
    }

    func testTheContestScreenExplainsHowToParticipateInTwoOrThreeSteps() {
        openContestFromHome(now: twelveDaysLeft)
        scrollTo("contest.howTo")
        XCTAssertTrue(app.staticTexts["Comment participer"].exists, "its heading")
        XCTAssertTrue(element("contest.howTo.step.1").exists, "step 1")
        XCTAssertTrue(element("contest.howTo.step.2").exists, "step 2")
        XCTAssertFalse(element("contest.howTo.step.4").exists, "no more than 3 steps")
    }

    func testTheContestScreenShowsTheDrawDayAndThePartnerMention() {
        openContestFromHome(now: twelveDaysLeft)
        scrollTo("contest.drawDate")
        XCTAssertTrue(element("contest.drawDate").label.contains("2 juillet"), element("contest.drawDate").label)
        XCTAssertEqual(element("contest.partner").label, "Partenaire")
        XCTAssertTrue(element("contest.demoCaption").exists, "the demo caption stays")
    }

    func testTheRulesAreCollapsedBehindLireLeReglementAndReadableSignedOut() {
        openContestFromHome(now: twelveDaysLeft)
        scrollTo("contest.rulesToggle")
        let toggle = app.buttons["Lire le règlement"]
        XCTAssertTrue(toggle.exists, "the disclosure")
        XCTAssertFalse(element("contest.rules").exists, "collapsed at first")
        toggle.tap()
        XCTAssertTrue(element("contest.rules").waitForExistence(timeout: uiWait), "opened")
        XCTAssertFalse(element("contest.rules").label.isEmpty, "the rules, signed out")
    }

    func testTheParticipateButtonIsCompactAndTheOptInIsStillOff() {
        openContestFromHome(now: twelveDaysLeft)
        scrollTo("contest.participate")
        let button = app.buttons["Participer"]
        XCTAssertTrue(button.exists)
        XCTAssertTrue(button.frame.width < app.frame.width * 0.6, "not a giant CTA: \(button.frame.width)")
        XCTAssertTrue(button.frame.height <= 56, "\(button.frame.height)")
        XCTAssertEqual(element("contest.optIn").value as? String, "0", "not pre-checked")
    }

    func testAfterParticipatingTheScreenConfirmsWithTheResultDay() {
        openContestFromHome(signedIn: true, now: twelveDaysLeft)
        scrollTo("contest.participate")
        app.buttons["Participer"].tap()
        let status = element("contest.status")
        XCTAssertTrue(status.waitForExistence(timeout: uiWait), "the confirmation")
        XCTAssertEqual(status.label, "Tu participes · résultat le 2 juillet")
        XCTAssertFalse(app.buttons["Participer"].exists, "the button is gone")
    }

    private func scrollTo(_ identifier: String) {
        var swipes = 0
        while !element(identifier).isHittable && swipes < 8 {
            app.swipeUp()
            swipes += 1
        }
    }
}
