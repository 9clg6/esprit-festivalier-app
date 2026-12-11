import Foundation
import Testing
import EFDomain

// Friends tab, variant B « On y va ensemble » (chosen by Clément on 2026-12-11; mockup amis-B).
// The need, as decided here:
// - « On y va ensemble »: one card per festival that is dated, not over, where I said « J'y vais » AND at least
//   one of my friends goes (the friends list only, never a stranger). Sorted by start then name. Empty: no card
//   (the screen hides the section). A period-only festival has no date for the chip: it never gets a card.
// - Card text, friends in the order given: 1 friend « Tom et toi »; 2 « Léa, Noah et toi »; 3 or more
//   « Léa, Noah et 2 autres » where « autres » counts the remaining friends AND me (3 friends: 2 autres,
//   4 friends: 3 autres). Avatars: the first 3 friends, overflowCount = friends beyond 3.
// - Date chip: « 3 – 5 juil. », across months « 30 juin – 2 juil. », one day « 14 juil. » (fr_FR, Paris).
// - « Mes amis (N) »: N = number of friends. Rows keep the order given.
// - Row line: « 4 festivals cet été · Rock »; « 1 festival cet été » (singular); no known genre: no « · »;
//   no festival: « Aucun festival pour l'instant ».
// - « cet été » = the summer window 1 June 00:00 to 1 September 00:00 (Paris) that contains `now`, or the next
//   one when `now` is on or after 1 September. A friend's festival counts when it overlaps that window
//   (a period-only festival counts when its period is « saison »), and it counts even if already over.
//   Festivals unknown to the catalogue are ignored.
// - Main genre = the most frequent first genre of the counted festivals; a tie goes to the genre of the
//   earliest counted festival. The label is shown as the catalogue writes it.

private let paris: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    calendar.locale = Locale(identifier: "fr_FR")
    return calendar
}()

private func date(_ iso: String) -> Date { try! Date(iso, strategy: .iso8601) }

private func festival(
    _ id: String, _ start: String, _ end: String, genres: [String] = [], name: String? = nil
) -> Festival {
    Festival(
        id: id, name: name ?? id.capitalized, city: "Rennes", latitude: 48.11, longitude: -1.68,
        startDate: date(start), endDate: date(end), genres: genres)
}

private func friend(_ name: String) -> SocialProfile {
    SocialProfile(id: "id-\(name)", pseudo: Pseudo("pseudo." + name.folding(options: .diacriticInsensitive, locale: nil).lowercased())!, displayName: name)
}

private let lea = friend("Léa"), tom = friend("Tom"), noah = friend("Noah"), manon = friend("Manon")
private let now = date("2026-12-11T12:00:00+01:00")

private let bobital = festival("bobital", "2027-07-03T00:00:00+02:00", "2027-07-05T23:59:00+02:00", genres: ["Pop"])
private let hellfest = festival(
    "hellfest", "2027-06-18T00:00:00+02:00", "2027-06-21T23:59:00+02:00", genres: ["Rock"])

private func overview(
    friends: [SocialProfile], going: [SocialProfile.ID: [Festival.ID]] = [:], mine: Set<Festival.ID> = [],
    catalog: [Festival], at now: Date = now
) -> FriendsOverview {
    FriendsOverview(
        friends: friends, festivalIDs: going, myGoing: mine, catalog: catalog, now: now, calendar: paris)
}

@Suite struct TogetherCardsTests {
    @Test func aFestivalIGoToWithAFriendGetsACard() {
        let result = overview(
            friends: [lea], going: [lea.id: ["bobital"]], mine: ["bobital"], catalog: [bobital])

        #expect(result.together.map(\.festival.id) == ["bobital"])
        #expect(result.together.first?.friends == [lea])
    }

    @Test func aFestivalWhereOnlyMyFriendGoesHasNoCard() {
        let result = overview(friends: [lea], going: [lea.id: ["bobital"]], mine: [], catalog: [bobital])

        #expect(result.together.isEmpty)
    }

    @Test func aFestivalWhereOnlyIGoHasNoCard() {
        let result = overview(friends: [lea], going: [lea.id: []], mine: ["bobital"], catalog: [bobital])

        #expect(result.together.isEmpty)
    }

    @Test func noFriendsMeansNoCardAndTheSectionIsHidden() {
        let result = overview(friends: [], mine: ["bobital"], catalog: [bobital])

        #expect(result.together.isEmpty)
    }

    @Test func aFestivalAlreadyOverHasNoCard() {
        let over = festival("over", "2026-07-03T00:00:00+02:00", "2026-07-05T23:59:00+02:00")
        let result = overview(friends: [lea], going: [lea.id: ["over"]], mine: ["over"], catalog: [over])

        #expect(result.together.isEmpty)
    }

    @Test func aFestivalInProgressKeepsItsCard() {
        let during = date("2027-07-04T12:00:00+02:00")
        let result = overview(
            friends: [lea], going: [lea.id: ["bobital"]], mine: ["bobital"], catalog: [bobital], at: during)

        #expect(result.together.map(\.festival.id) == ["bobital"])
    }

    @Test func aPeriodOnlyFestivalHasNoCardBecauseTheChipNeedsDates() {
        let vague = Festival(
            id: "vague", name: "Vague", city: "Brest", latitude: 48.39, longitude: -4.48, timing: .period(.saison))
        let result = overview(friends: [lea], going: [lea.id: ["vague"]], mine: ["vague"], catalog: [vague])

        #expect(result.together.isEmpty)
    }

    @Test func aFestivalMissingFromTheCatalogueIsIgnored() {
        let result = overview(friends: [lea], going: [lea.id: ["ghost"]], mine: ["ghost"], catalog: [bobital])

        #expect(result.together.isEmpty)
    }

    @Test func cardsAreSortedByStartDateThenName() {
        let sameStartB = festival("b", "2027-06-18T00:00:00+02:00", "2027-06-19T23:59:00+02:00", name: "Bravo")
        let sameStartA = festival("a", "2027-06-18T00:00:00+02:00", "2027-06-19T23:59:00+02:00", name: "Alpha")
        let result = overview(
            friends: [lea],
            going: [lea.id: ["bobital", "b", "hellfest", "a"]], mine: ["bobital", "b", "hellfest", "a"],
            catalog: [bobital, sameStartB, hellfest, sameStartA])

        #expect(result.together.map(\.festival.name) == ["Alpha", "Bravo", "Hellfest", "Bobital"])
    }

    @Test func aFriendWhoGoesToTwoFestivalsIsOnBothCards() {
        let result = overview(
            friends: [lea], going: [lea.id: ["bobital", "hellfest"]], mine: ["bobital", "hellfest"],
            catalog: [bobital, hellfest])

        #expect(result.together.allSatisfy { $0.friends == [lea] })
    }

    @Test func aGoingPersonWhoIsNotInMyFriendsIsNotCounted() {
        let stranger = friend("Zoe")
        let result = overview(
            friends: [lea], going: [lea.id: [], stranger.id: ["bobital"]], mine: ["bobital"], catalog: [bobital])

        #expect(result.together.isEmpty)
    }
}

@Suite struct TogetherCardTextTests {
    private func text(_ friends: [SocialProfile]) -> String? {
        let going = Dictionary(uniqueKeysWithValues: friends.map { ($0.id, ["bobital"]) })
        return overview(friends: friends, going: going, mine: ["bobital"], catalog: [bobital]).together.first?.text
    }

    @Test func oneFriendReadsNameAndToi() { #expect(text([tom]) == "Tom et toi") }

    @Test func twoFriendsReadBothNamesAndToi() { #expect(text([lea, noah]) == "Léa, Noah et toi") }

    @Test func threeFriendsReadTwoNamesAndTwoAutres() {
        #expect(text([lea, noah, tom]) == "Léa, Noah et 2 autres")
    }

    @Test func fourFriendsReadTwoNamesAndThreeAutres() {
        #expect(text([lea, noah, tom, manon]) == "Léa, Noah et 3 autres")
    }

    @Test func avatarsShowTheFirstThreeFriendsAndCountTheRest() throws {
        let five = [lea, noah, tom, manon, friend("Zoe")]
        let going = Dictionary(uniqueKeysWithValues: five.map { ($0.id, ["bobital"]) })
        let card = try #require(
            overview(friends: five, going: going, mine: ["bobital"], catalog: [bobital]).together.first)

        #expect(card.avatarNames == ["Léa", "Noah", "Tom"])
        #expect(card.overflowCount == 2)
    }

    @Test func withThreeFriendsOrFewerThereIsNoOverflow() throws {
        let card = try #require(
            overview(friends: [lea, noah, tom], going: [lea.id: ["bobital"], noah.id: ["bobital"],
                                                        tom.id: ["bobital"]],
                     mine: ["bobital"], catalog: [bobital]).together.first)

        #expect(card.avatarNames == ["Léa", "Noah", "Tom"])
        #expect(card.overflowCount == 0)
    }
}

@Suite struct TogetherCardDateChipTests {
    private func chip(_ start: String, _ end: String) -> String? {
        let one = festival("x", start, end)
        return overview(friends: [lea], going: [lea.id: ["x"]], mine: ["x"], catalog: [one]).together.first?.dateText
    }

    @Test func aFestivalInOneMonthReadsDaysThenMonth() {
        #expect(chip("2027-07-03T00:00:00+02:00", "2027-07-05T23:59:00+02:00") == "3 – 5 juil.")
    }

    @Test func aFestivalAcrossTwoMonthsReadsBothMonths() {
        #expect(chip("2027-06-30T00:00:00+02:00", "2027-07-02T23:59:00+02:00") == "30 juin – 2 juil.")
    }

    @Test func aOneDayFestivalReadsOneDate() {
        #expect(chip("2027-07-14T00:00:00+02:00", "2027-07-14T23:59:00+02:00") == "14 juil.")
    }
}

@Suite struct FriendRowTests {
    @Test func theTitleCountsMyFriends() {
        #expect(overview(friends: [lea, tom, noah, manon], catalog: []).friendsTitle == "Mes amis (4)")
    }

    @Test func rowsKeepTheOrderGiven() {
        let result = overview(friends: [lea, tom, noah, manon], catalog: [])

        #expect(result.rows.map(\.friend.displayName) == ["Léa", "Tom", "Noah", "Manon"])
    }

    @Test func aFriendWithoutFestivalSaysSo() throws {
        let row = try #require(overview(friends: [manon], catalog: [bobital]).rows.first)

        #expect(row.festivalCount == 0)
        #expect(row.mainGenre == nil)
        #expect(row.line == "Aucun festival pour l'instant")
    }

    @Test func theLineGivesTheCountAndTheMainGenre() throws {
        let four = ["a", "b", "c", "d"].enumerated().map { index, id in
            festival(id, "2027-06-0\(index + 1)T00:00:00+02:00", "2027-06-0\(index + 1)T23:00:00+02:00",
                     genres: ["Rock"])
        }
        let row = try #require(
            overview(friends: [lea], going: [lea.id: ["a", "b", "c", "d"]], catalog: four).rows.first)

        #expect(row.festivalCount == 4)
        #expect(row.mainGenre == "Rock")
        #expect(row.line == "4 festivals cet été · Rock")
    }

    @Test func oneFestivalIsSingular() throws {
        let row = try #require(overview(friends: [tom], going: [tom.id: ["hellfest"]], catalog: [hellfest]).rows.first)

        #expect(row.line == "1 festival cet été · Rock")
    }

    @Test func withoutAKnownGenreTheLineStopsAfterTheCount() throws {
        let plain = festival("plain", "2027-07-01T00:00:00+02:00", "2027-07-02T23:00:00+02:00")
        let row = try #require(overview(friends: [tom], going: [tom.id: ["plain"]], catalog: [plain]).rows.first)

        #expect(row.mainGenre == nil)
        #expect(row.line == "1 festival cet été")
    }

    @Test func theMainGenreIsTheMostFrequentFirstGenre() throws {
        let rock1 = festival("r1", "2027-06-01T00:00:00+02:00", "2027-06-02T00:00:00+02:00", genres: ["Rock"])
        let rock2 = festival("r2", "2027-06-10T00:00:00+02:00", "2027-06-11T00:00:00+02:00", genres: ["Rock", "Pop"])
        let metal = festival("m1", "2027-06-20T00:00:00+02:00", "2027-06-21T00:00:00+02:00", genres: ["Métal"])
        let row = try #require(
            overview(friends: [lea], going: [lea.id: ["m1", "r1", "r2"]], catalog: [rock1, rock2, metal]).rows.first)

        #expect(row.mainGenre == "Rock")
    }

    @Test func aGenreTieGoesToTheEarliestFestival() throws {
        let early = festival("e", "2027-06-01T00:00:00+02:00", "2027-06-02T00:00:00+02:00", genres: ["Électro"])
        let late = festival("l", "2027-08-01T00:00:00+02:00", "2027-08-02T00:00:00+02:00", genres: ["Rock"])
        let row = try #require(overview(friends: [lea], going: [lea.id: ["l", "e"]], catalog: [early, late]).rows.first)

        #expect(row.mainGenre == "Électro")
    }

    @Test func aFestivalOutsideTheSummerDoesNotCount() throws {
        let winter = festival("w", "2027-02-01T00:00:00+01:00", "2027-02-03T00:00:00+01:00", genres: ["Folk"])
        let row = try #require(
            overview(friends: [lea], going: [lea.id: ["w", "hellfest"]], catalog: [winter, hellfest]).rows.first)

        #expect(row.festivalCount == 1)
        #expect(row.mainGenre == "Rock")
    }

    @Test func onlyOutsideTheSummerMeansNoFestivalYet() throws {
        let winter = festival("w", "2027-02-01T00:00:00+01:00", "2027-02-03T00:00:00+01:00")
        let row = try #require(overview(friends: [lea], going: [lea.id: ["w"]], catalog: [winter]).rows.first)

        #expect(row.line == "Aucun festival pour l'instant")
    }

    @Test func aFestivalOverlappingTheSummerStartCounts() throws {
        let edge = festival("edge", "2027-05-30T00:00:00+02:00", "2027-06-01T12:00:00+02:00")
        #expect(try #require(overview(friends: [lea], going: [lea.id: ["edge"]], catalog: [edge]).rows.first)
            .festivalCount == 1)
    }

    @Test func aFestivalEndingBeforeJuneDoesNotCount() throws {
        let before = festival("before", "2027-05-29T00:00:00+02:00", "2027-05-31T23:59:00+02:00")
        #expect(try #require(overview(friends: [lea], going: [lea.id: ["before"]], catalog: [before]).rows.first)
            .festivalCount == 0)
    }

    @Test func aPeriodOnlyFestivalOfTheSeasonCountsButNotOtherPeriods() throws {
        let season = Festival(
            id: "s", name: "S", city: "Brest", latitude: 48, longitude: -4, timing: .period(.saison))
        let spring = Festival(
            id: "p", name: "P", city: "Brest", latitude: 48, longitude: -4, timing: .period(.avantSaison))
        let row = try #require(overview(friends: [lea], going: [lea.id: ["s", "p"]], catalog: [season, spring]).rows.first)

        #expect(row.festivalCount == 1)
    }

    @Test func aSummerFestivalAlreadyOverStillCountsInJuly() throws {
        let july = date("2027-07-20T12:00:00+02:00")
        let row = try #require(
            overview(friends: [lea], going: [lea.id: ["hellfest"]], catalog: [hellfest], at: july).rows.first)

        #expect(row.festivalCount == 1)
    }

    @Test func aFriendIsNotCountedForAFestivalUnknownToTheCatalogue() throws {
        let row = try #require(overview(friends: [lea], going: [lea.id: ["ghost"]], catalog: [hellfest]).rows.first)

        #expect(row.festivalCount == 0)
    }
}

@Suite struct SummerSeasonTests {
    private func season(_ iso: String) -> DateInterval { FriendsOverview.season(now: date(iso), calendar: paris) }

    private let summer2027 = DateInterval(
        start: date("2027-06-01T00:00:00+02:00"), end: date("2027-09-01T00:00:00+02:00"))

    @Test func inDecemberTheSeasonIsNextSummer() { #expect(season("2026-12-11T12:00:00+01:00") == summer2027) }

    @Test func inJulyTheSeasonIsThisSummer() { #expect(season("2027-07-15T12:00:00+02:00") == summer2027) }

    @Test func onThe31stOfAugustLateInParisItIsStillThisSummer() {
        #expect(season("2027-08-31T23:30:00+02:00") == summer2027)
    }

    @Test func onThe1stOfSeptemberJustAfterMidnightInParisItIsNextSummer() {
        #expect(season("2027-09-01T00:30:00+02:00") == DateInterval(
            start: date("2028-06-01T00:00:00+02:00"), end: date("2028-09-01T00:00:00+02:00")))
    }

    @Test func inMayItIsTheComingSummer() { #expect(season("2027-05-01T12:00:00+02:00") == summer2027) }
}
