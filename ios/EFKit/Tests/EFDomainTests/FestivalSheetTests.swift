import Foundation
import Testing
import EFDomain

// STORY-093 « Fiche festival : nouvelle mise en page » (E5; owner validated mockup A2 on 2026-12-09).
// Need: tiles « Billets » / « J'y vais » / « Itinéraire » / « Site » in one row; an invitation is ONE row
// « <Prénom> t'invite » (the old « J'y vais ! » button of « Qui y va » is gone); « Qui y va » is one row
// « Léa et N autres y vont »; « Programmation » is a row of round artist avatars (initials) + « N artistes ›»;
// « Timetable » is a row of day cards (day, headliners, « + n concerts »), hidden without timetable.
// Assumed API (EFDomain, new file FestivalSheet.swift; the SwiftUI view only draws what it says):
//   FestivalSheet(detail: FestivalDetail, artists: [Artist], participants: Participants?, isGoing: Bool,
//                 invitation: InvitationCardContent?, calendar: Calendar, now: Date)
//   .tiles: [FestivalSheet.Tile]            enum Tile: Equatable { tickets(URL), going(isOn: Bool), directions, website(URL) }
//                                           always in that order; an absent tile is not in the array
//   .invitationText: String?                « Léa t'invite »; nil without invitation
//   .whoGoes: FestivalSheet.WhoGoes?        { text, avatarNames, accessibilityLabel, showsDemoData }; nil: no row
//   .artistAvatars: [FestivalSheet.ArtistAvatar]   { id, name, initials }, first 8 of `artists`, in order
//   .artistCountText: String?               « 12 artistes » (all artists, not only the 8), « 1 artiste »; nil: no section
//   .dayCards: [FestivalSheet.DayCard]      { date, label, headliners: [String], moreText: String? }; [] hides the section
// Decisions specified here (open to the owner, listed in the report):
// - « Billets »: absent without ticket URL (today's behaviour); opens `TicketLink.url(for:)` (tracking included).
// - « J'y vais » tile: absent once the festival is over (today's `GoingBlock` is nil then); `isOn` is `isGoing`.
// - « Site »: `Festival.website` is never nil in the data; the tile is absent unless the scheme is http or https.
// - « Itinéraire »: always there (today's behaviour).
// - Invitation text: the existing `InvitationCard.title` forms (« Léa et Tom t'invitent », « Léa, Tom et 1 autre ami
//   t'invitent »).
// - « Qui y va »: first friend named, N = total - 1 (me included in the others), at least friends - 1;
//   « Léa y va » when N = 0; no friend: the existing total line (« 128 y vont », « Tu y vas »); nothing: nil.
// - Initials: first letter of each of the first two words, uppercased (« Bring Me The Horizon » is « BM »).
// - Day cards: festival days as `Timetable` (06:00 to 06:00); headliners = the two sets starting latest that day,
//   latest first, by artist name; a set whose artist is unknown is never a headliner; moreText = « + n concerts » with
//   n = the day's other sets, « + 1 concert », nil when 0; label « jeu. 17 juin » (fr_FR, Paris).

private let paris: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    calendar.locale = Locale(identifier: "fr_FR")
    return calendar
}()

private let now = try! Date("2026-12-09T12:00:00+01:00", strategy: .iso8601)

private func iso(_ text: String) -> Date { try! Date(text, strategy: .iso8601) }

private func person(_ id: String, _ name: String) -> SocialProfile {
    SocialProfile(id: id, pseudo: Pseudo("u." + id) ?? Pseudo("fixture")!, displayName: name)
}

private struct Slot {
    let id: String
    let artist: String
    let stage: String
    let start: String
}

private func detail(
    ticket: String? = "https://tickets.example.org/",
    website: String = "https://www.example.org/",
    endsOn end: String = "2027-06-20T23:59:00+02:00",
    sets: [Slot] = []
) -> FestivalDetail {
    let festival = Festival(
        id: "hellfest", name: "Hellfest", city: "Clisson", latitude: 47.09, longitude: -1.28,
        startDate: iso("2027-06-17T00:00:00+02:00"), endDate: iso(end), website: URL(string: website)!,
        description: "", ticketURL: ticket.flatMap { URL(string: $0) })
    return FestivalDetail(
        festival: festival,
        stages: [Stage(id: "main", festivalId: "hellfest", name: "Main"), Stage(id: "tent", festivalId: "hellfest", name: "Tent")],
        performances: sets.map {
            let start = iso($0.start)
            return Performance(
                id: $0.id, festivalId: "hellfest", stageId: $0.stage, artistId: $0.artist, start: start,
                end: start.addingTimeInterval(3_600))
        })
}

private func sheet(
    _ detail: FestivalDetail = detail(), artists: [Artist] = [], participants: Participants? = nil,
    isGoing: Bool = false, invitation: InvitationCardContent? = nil, at date: Date = now
) -> FestivalSheet {
    FestivalSheet(
        detail: detail, artists: artists, participants: participants, isGoing: isGoing, invitation: invitation,
        calendar: paris, now: date)
}

private func people(_ names: [String], total: Int?, isDemo: Bool = false) -> Participants {
    Participants(friends: names.map { person($0.lowercased(), $0) }, total: total, isDemo: isDemo)
}

@Suite struct FestivalSheetTilesTests {
    @Test func theFourTilesComeInTheOrderOfTheMockup() throws {
        let festival = detail()
        let tiles = sheet(festival).tiles
        let tickets = try #require(TicketLink.url(for: festival.festival))
        #expect(tiles == [.tickets(tickets), .going(isOn: false), .directions, .website(URL(string: "https://www.example.org/")!)])
    }

    @Test func withoutATicketLinkThereIsNoBilletsTile() {
        let tiles = sheet(detail(ticket: nil)).tiles
        #expect(tiles.count == 3)
        #expect(!tiles.contains { if case .tickets = $0 { true } else { false } })
    }

    @Test func theGoingTileShowsMyState() {
        #expect(sheet(isGoing: true).tiles.contains(.going(isOn: true)))
        #expect(sheet(isGoing: false).tiles.contains(.going(isOn: false)))
    }

    @Test func onceTheFestivalIsOverThereIsNoGoingTile() {
        let later = iso("2027-06-25T10:00:00+02:00")
        let tiles = sheet(at: later).tiles
        #expect(!tiles.contains(.going(isOn: true)) && !tiles.contains(.going(isOn: false)))
        #expect(tiles.contains(.directions), "the route is still offered")
    }

    @Test func aWebsiteThatIsNotHttpHasNoSiteTile() {
        let tiles = sheet(detail(website: "mailto:contact@example.org")).tiles
        #expect(!tiles.contains { if case .website = $0 { true } else { false } })
        #expect(tiles.count == 3)
    }

    @Test func aPlainHttpWebsiteKeepsItsSiteTile() {
        #expect(sheet(detail(website: "http://www.example.org/")).tiles.contains(.website(URL(string: "http://www.example.org/")!)))
    }
}

@Suite struct FestivalSheetInvitationTests {
    private func card(_ names: [String]) -> InvitationCardContent {
        InvitationCardContent(
            festival: detail().festival, inviters: names.map { person($0.lowercased(), $0) }, invitationIDs: ["i1"])
    }

    @Test func noInvitationNoRow() {
        #expect(sheet().invitationText == nil)
    }

    @Test func oneInviterIsNamedInOneCompactLine() {
        #expect(sheet(invitation: card(["Léa"])).invitationText == "Léa t'invite")
    }

    @Test func twoInvitersShareTheLine() {
        #expect(sheet(invitation: card(["Léa", "Tom"])).invitationText == "Léa et Tom t'invitent")
    }

    @Test func theGoingTileStaysWhileAnInvitationIsPending() {
        #expect(sheet(invitation: card(["Léa"])).tiles.contains(.going(isOn: false)))
    }
}

@Suite struct FestivalSheetWhoGoesTests {
    @Test func oneFriendAndTheTotalGiveTheOtherPeople() throws {
        let row = try #require(sheet(participants: people(["Léa"], total: 128)).whoGoes)
        #expect(row.text == "Léa et 127 autres y vont")
        #expect(row.avatarNames == ["Léa"])
    }

    @Test func theAvatarsAreTheFirstThreeFriendsAndTheFirstOneIsNamed() throws {
        let row = try #require(sheet(participants: people(["Léa", "Tom", "Karim", "Inès"], total: 40)).whoGoes)
        #expect(row.text == "Léa et 39 autres y vont")
        #expect(row.avatarNames == ["Léa", "Tom", "Karim"])
    }

    @Test func oneOtherPersonIsInTheSingular() throws {
        #expect(try #require(sheet(participants: people(["Léa"], total: 2)).whoGoes).text == "Léa et 1 autre y vont")
    }

    @Test func withoutACounterTheOtherFriendsAreCounted() throws {
        #expect(try #require(sheet(participants: people(["Léa", "Tom", "Karim"], total: nil)).whoGoes).text == "Léa et 2 autres y vont")
    }

    @Test func aTotalSmallerThanTheFriendsNeverCountsFewerThanTheFriends() throws {
        #expect(try #require(sheet(participants: people(["Léa", "Tom", "Karim"], total: 1)).whoGoes).text == "Léa et 2 autres y vont")
    }

    @Test func aLoneFriendIsNamedInTheSingular() throws {
        #expect(try #require(sheet(participants: people(["Léa"], total: nil)).whoGoes).text == "Léa y va")
        #expect(try #require(sheet(participants: people(["Léa"], total: 1)).whoGoes).text == "Léa y va")
    }

    @Test func withoutFriendsTheTotalSpeaksAlone() throws {
        let row = try #require(sheet(participants: people([], total: 128)).whoGoes)
        #expect(row.text == "128 y vont")
        #expect(row.avatarNames.isEmpty)
        #expect(try #require(sheet(participants: people([], total: 1), isGoing: true).whoGoes).text == "Tu y vas")
    }

    @Test func nothingToSayMeansNoRow() {
        #expect(sheet(participants: people([], total: nil)).whoGoes == nil)
        #expect(sheet(participants: nil).whoGoes == nil)
    }

    @Test func onceTheFestivalIsOverThereIsNoRow() {
        let later = iso("2027-06-25T10:00:00+02:00")
        #expect(sheet(participants: people(["Léa"], total: 128), at: later).whoGoes == nil)
    }

    @Test func theRowIsOneVoiceOverSentenceAndKnowsTheDemoData() throws {
        let row = try #require(sheet(participants: people(["Léa"], total: 128, isDemo: true)).whoGoes)
        #expect(row.accessibilityLabel == "Léa et 127 autres y vont")
        #expect(row.showsDemoData)
        #expect(try #require(sheet(participants: people(["Léa"], total: 128, isDemo: false)).whoGoes).showsDemoData == false)
    }
}

@Suite struct FestivalSheetLineupTests {
    private func artists(_ names: [String]) -> [Artist] {
        names.enumerated().map { Artist(id: "a\($0.offset)", name: $0.element) }
    }

    @Test func theAvatarsKeepTheLineupOrderAndShowInitials() {
        let avatars = sheet(artists: artists(["Gojira", "Bring Me The Horizon", "Émilie Jolie"])).artistAvatars
        #expect(avatars.map(\.name) == ["Gojira", "Bring Me The Horizon", "Émilie Jolie"])
        #expect(avatars.map(\.initials) == ["G", "BM", "ÉJ"])
    }

    @Test func atMostEightAvatarsButTheCountIsTheWholeLineup() {
        let names = (1...12).map { "Artiste \($0)" }
        let result = sheet(artists: artists(names))
        #expect(result.artistAvatars.count == 8)
        #expect(result.artistAvatars.map(\.name) == Array(names.prefix(8)))
        #expect(result.artistCountText == "12 artistes")
    }

    @Test func oneArtistIsInTheSingular() {
        #expect(sheet(artists: artists(["Gojira"])).artistCountText == "1 artiste")
    }

    @Test func withoutArtistsThereIsNoSection() {
        let result = sheet(artists: [])
        #expect(result.artistAvatars.isEmpty)
        #expect(result.artistCountText == nil)
    }
}

@Suite struct FestivalSheetDayCardsTests {
    private static let names = ["g": "Gojira", "m": "Metallica", "s": "Slayer", "k": "Korn", "a": "Alcest", "p": "Powerwolf"]
    private let known = Self.names.map { Artist(id: $0.key, name: $0.value) }

    // Thursday 17 June 2027 has 5 sets (one after midnight, still Thursday's festival day), Friday has 2,
    // Saturday has 1. Times are Paris summer time.
    private let timetable = detail(sets: [
        Slot(id: "1", artist: "a", stage: "main", start: "2027-06-17T14:00:00+02:00"),
        Slot(id: "2", artist: "p", stage: "tent", start: "2027-06-17T16:00:00+02:00"),
        Slot(id: "3", artist: "k", stage: "main", start: "2027-06-17T18:00:00+02:00"),
        Slot(id: "4", artist: "s", stage: "main", start: "2027-06-17T21:00:00+02:00"),
        Slot(id: "5", artist: "m", stage: "main", start: "2027-06-18T01:00:00+02:00"),
        Slot(id: "6", artist: "g", stage: "main", start: "2027-06-18T17:00:00+02:00"),
        Slot(id: "7", artist: "m", stage: "tent", start: "2027-06-18T22:00:00+02:00"),
        Slot(id: "8", artist: "s", stage: "tent", start: "2027-06-19T20:00:00+02:00")
    ])

    @Test func oneCardPerFestivalDayInOrderWithItsLabel() {
        let cards = sheet(timetable, artists: known).dayCards
        #expect(cards.map(\.label) == ["jeu. 17 juin", "ven. 18 juin", "sam. 19 juin"])
    }

    @Test func theHeadlinersAreTheTwoLatestSetsLatestFirstAndTheRestIsCounted() throws {
        let thursday = try #require(sheet(timetable, artists: known).dayCards.first)
        // The 01:00 set of Metallica closes Thursday's festival day (06:00 to 06:00).
        #expect(thursday.headliners == ["Metallica", "Slayer"])
        #expect(thursday.moreText == "+ 3 concerts")
    }

    @Test func aDayWithTwoSetsHasNoMoreLine() throws {
        let friday = try #require(sheet(timetable, artists: known).dayCards.dropFirst().first)
        #expect(friday.headliners == ["Metallica", "Gojira"])
        #expect(friday.moreText == nil)
    }

    @Test func aDayWithOneSetHasOneHeadlinerAndNoMoreLine() throws {
        let saturday = try #require(sheet(timetable, artists: known).dayCards.last)
        #expect(saturday.headliners == ["Slayer"])
        #expect(saturday.moreText == nil)
    }

    @Test func oneOtherConcertIsInTheSingular() throws {
        let three = detail(sets: [
            Slot(id: "1", artist: "a", stage: "main", start: "2027-06-17T14:00:00+02:00"),
            Slot(id: "2", artist: "k", stage: "main", start: "2027-06-17T18:00:00+02:00"),
            Slot(id: "3", artist: "s", stage: "main", start: "2027-06-17T21:00:00+02:00")
        ])
        #expect(try #require(sheet(three, artists: known).dayCards.first).moreText == "+ 1 concert")
    }

    @Test func aSetWithAnUnknownArtistIsNeverAHeadliner() throws {
        let unknown = detail(sets: [
            Slot(id: "1", artist: "k", stage: "main", start: "2027-06-17T18:00:00+02:00"),
            Slot(id: "2", artist: "s", stage: "main", start: "2027-06-17T20:00:00+02:00"),
            Slot(id: "3", artist: "ghost", stage: "main", start: "2027-06-17T22:00:00+02:00")
        ])
        let card = try #require(sheet(unknown, artists: known).dayCards.first)
        #expect(card.headliners == ["Slayer", "Korn"])
        #expect(card.moreText == "+ 1 concert", "the unknown set is still a concert of the day")
    }

    @Test func withoutATimetableThereAreNoCards() {
        #expect(sheet(detail(sets: []), artists: known).dayCards.isEmpty)
    }
}
