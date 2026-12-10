import Foundation
import Testing
import EFDomain

// Decision 2026-12-10: a festival known only by its period (avant-saison, saison, apres-saison) is shown in the
// general lists, search and map, but it is left out of everything that needs a date: the date filters
// ("Ce week-end", "Ce mois-ci", chosen dates), the home "Ce week-end" block and the J-7 / J-1 reminders.
//
// Sort rule (simplest coherent one, applies everywhere a list is ordered by start): festivals with dates first,
// in their usual order; then the period-only ones, by period (avant-saison, saison, apres-saison), then name.
// A period-only festival is never "ended" (nothing says it is), so it is never dropped as past.
//
// Assumed API: the existing signatures do not change.
//   FestivalList.sections: dated months as today, then one section per period present, titled by the period label
//     in capitals ("JANVIER – MAI", "JUIN – AOÛT", "SEPTEMBRE – DÉCEMBRE"), in that order.

private let june2027 = ("2027-06-17T00:00:00+02:00", "2027-06-20T23:59:00+02:00")
private let aug2027 = ("2027-08-05T00:00:00+02:00", "2027-08-07T23:59:00+02:00")

private func dated(_ id: String, _ window: (String, String), partner: PartnerExtras? = nil) -> Festival {
    datedFestival(id, from: window.0, to: window.1, partner: partner)
}

private func ids(_ festivals: [Festival]) -> [String] { festivals.map(\.id) }

@Suite struct PeriodFestivalFilterTests {
    private func ids(_ filter: FestivalFilter, _ festivals: [Festival]) -> [String] {
        filter.apply(to: festivals, now: periodNow, calendar: periodParis).map(\.id)
    }

    // Friday 27 to Sunday 29 November 2026, the weekend after `periodNow`.
    private let thisWeekendFest = datedFestival(
        "weekend", from: "2026-11-27T18:00:00+01:00", to: "2026-11-29T23:00:00+01:00")
    private let thisMonthFest = datedFestival(
        "month", from: "2026-11-30T10:00:00+01:00", to: "2026-11-30T23:00:00+01:00")
    private let anyPeriod = periodFestival("p", .avantSaison)

    @Test func withoutADateFilterAPeriodFestivalIsListed() {
        #expect(ids(FestivalFilter(), [thisWeekendFest, anyPeriod]) == ["weekend", "p"])
    }

    @Test func thisWeekendLeavesOutAPeriodFestival() {
        #expect(ids(FestivalFilter(period: .thisWeekend), [thisWeekendFest, anyPeriod]) == ["weekend"])
    }

    @Test func thisMonthLeavesOutAPeriodFestival() {
        #expect(ids(FestivalFilter(period: .thisMonth), [thisMonthFest, anyPeriod]) == ["month"])
    }

    @Test func chosenDatesLeaveOutAPeriodFestival() {
        let window = DateInterval(start: periodDate("2026-11-01T00:00:00+01:00"), end: periodDate("2027-12-31T00:00:00+01:00"))
        #expect(ids(FestivalFilter(period: .dates(window)), [thisWeekendFest, anyPeriod]) == ["weekend"])
    }

    @Test func searchFindsAPeriodFestival() {
        #expect(ids(FestivalFilter(searchText: "p"), [thisWeekendFest, anyPeriod]) == ["p"])
    }

    @Test func aRegionFindsAPeriodFestival() {
        let bretagne = Festival(
            id: "r", name: "r", city: "Ville", region: "Bretagne", latitude: 48, longitude: -2, timing: .period(.saison))
        #expect(ids(FestivalFilter(place: .region("Bretagne")), [thisWeekendFest, bretagne]) == ["r"])
    }

    @Test func aGenreFindsAPeriodFestival() {
        let jazz = Festival(
            id: "j", name: "j", city: "Ville", latitude: 48, longitude: 2, timing: .period(.saison), genres: ["Jazz"])
        #expect(ids(FestivalFilter(genres: ["Jazz"]), [thisWeekendFest, jazz]) == ["j"])
    }
}

@Suite struct PeriodFestivalListTests {
    private func sections(_ festivals: [Festival]) -> [FestivalListSection] {
        FestivalList.sections(from: festivals, now: periodNow, calendar: periodParis)
    }

    @Test func aPeriodFestivalIsListedInASectionTitledByItsPeriod() {
        let result = sections([periodFestival("p", .saison)])

        #expect(result.map(\.title) == ["JUIN – AOÛT"])
        #expect(ids(result[0].festivals) == ["p"])
    }

    @Test func periodSectionsComeAfterTheDatedMonthsInSeasonOrder() {
        let result = sections([
            periodFestival("late", .apresSaison), periodFestival("early", .avantSaison),
            dated("hellfest", june2027), periodFestival("mid", .saison)
        ])

        #expect(result.map(\.title) == ["JUIN 2027", "JANVIER – MAI", "JUIN – AOÛT", "SEPTEMBRE – DÉCEMBRE"])
        #expect(result.map { ids($0.festivals) } == [["hellfest"], ["early"], ["mid"], ["late"]])
    }

    @Test func periodFestivalsOfOneSeasonAreSortedByName() {
        let result = sections([periodFestival("b"), periodFestival("a")])

        #expect(result.map { ids($0.festivals) } == [["a", "b"]])
    }

    @Test func aPeriodFestivalIsNeverDroppedAsEnded() {
        let farFuture = periodDate("2030-01-01T00:00:00+01:00")
        let result = FestivalList.sections(from: [periodFestival("p")], now: farFuture, calendar: periodParis)

        #expect(result.flatMap(\.festivals).map(\.id) == ["p"])
    }

    @Test func aPeriodPartnerIsInTheFeaturedCardsAfterTheDatedPartners() {
        let paid = PartnerExtras(tier: .miseEnAvant)
        let result = FestivalList.partners(
            from: [periodFestival("p", partner: paid), dated("d", aug2027, partner: paid), periodFestival("n")],
            now: periodNow)

        #expect(ids(result) == ["d", "p"])
    }
}

@Suite struct PeriodFestivalHomeFeedTests {
    private func feed(_ festivals: [Festival]) -> HomeFeed {
        HomeFeed.compose(
            festivals: festivals, lineups: [], artists: [], articles: [], now: periodNow, calendar: periodParis)
    }

    @Test func aPeriodFestivalIsNeverInTheWeekendBlock() {
        let result = feed([periodFestival("p")])

        #expect(result.weekend.isEmpty)
        #expect(result.weekendPeriod == .thisMonth)
    }

    @Test func aPeriodFestivalDoesNotTakeTheSlotOfADatedWeekendFestival() {
        let weekend = datedFestival("weekend", from: "2026-11-27T18:00:00+01:00", to: "2026-11-29T23:00:00+01:00")

        #expect(ids(feed([periodFestival("p"), weekend]).weekend) == ["weekend"])
    }
}

@Suite struct PeriodFestivalLineupTests {
    private let artists = [Artist(id: "a1", name: "Artiste")]

    private func lineup(_ festival: String, announced: String = "2026-11-20T10:00:00+01:00") -> Lineup {
        Lineup(festivalId: festival, announcedOn: periodDate(announced), artistIds: ["a1"])
    }

    @Test func aPeriodFestivalLineupIsInTheFeed() {
        let feed = Lineups.feed(lineups: [lineup("p")], festivals: [periodFestival("p")], artists: artists, now: periodNow)

        #expect(feed.map(\.id) == ["p"])
    }

    @Test func atTheSameAnnouncementDateADatedFestivalComesBeforeAPeriodOne() {
        let feed = Lineups.feed(
            lineups: [lineup("p"), lineup("d")], festivals: [periodFestival("p"), dated("d", june2027)],
            artists: artists, now: periodNow)

        #expect(feed.map(\.id) == ["d", "p"])
    }

    @Test func theArtistPageListsDatedFestivalsThenPeriodOnes() {
        let result = Lineups.upcomingFestivals(
            of: "a1", lineups: [lineup("p"), lineup("d"), lineup("e")],
            festivals: [periodFestival("p"), dated("d", aug2027), dated("e", june2027)], now: periodNow)

        #expect(ids(result) == ["e", "d", "p"])
    }
}

@Suite struct PeriodFestivalMyFestivalsTests {
    private func sections(_ favorites: [Festival]) -> MyFestivalsSections {
        MyFestivals.sections(favorites: favorites, now: periodNow, calendar: periodParis)
    }

    @Test func aPeriodFavoriteIsUpcomingNeverNextNorPast() {
        let result = sections([periodFestival("p")])

        #expect(result.next == nil)
        #expect(ids(result.upcoming) == ["p"])
        #expect(result.past.isEmpty)
    }

    @Test func aPeriodFavoriteNeverBecomesTheNextFestival() {
        let tomorrow = datedFestival("d", from: "2026-11-26T20:00:00+01:00", to: "2026-11-27T23:00:00+01:00")
        let result = sections([periodFestival("p"), tomorrow])

        #expect(result.next?.festival.id == "d")
        #expect(ids(result.upcoming) == ["p"])
    }

    @Test func periodFavoritesComeAfterTheDatedOnesInUpcoming() {
        let result = sections([periodFestival("p"), dated("e", aug2027), dated("d", june2027)])

        #expect(ids(result.upcoming) == ["d", "e", "p"])
    }
}

@Suite struct PeriodFestivalInvitationTests {
    @Test func aPeriodFestivalInvitationHasACardAfterTheDatedOnes() {
        let cards = InvitationCards.cards(
            from: [invitation("i1", from: "lea", to: "me", festival: "p"),
                   invitation("i2", from: "lea", to: "me", festival: "d")],
            festivals: [periodFestival("p"), festival("d", endsIn: 10)], now: socialNow)

        #expect(cards.map(\.id) == ["d", "p"])
    }

    @Test func iCanInviteAFriendToAPeriodFestivalIGoTo() {
        let refusal = SocialRules.inviteRefusal(
            from: "me", to: "lea", festival: periodFestival("p"), now: socialNow,
            friends: [pair("me", "lea")], going: ["me": ["p"]], previous: [])

        #expect(refusal == nil)
    }
}

@Suite struct PeriodFestivalGoingTests {
    @Test func aPeriodFestivalHasTheGoingBlock() {
        let block = GoingBlock(
            festival: periodFestival("p"), isGoing: true,
            participants: Participants(friends: [], total: 5, isDemo: true), now: periodNow)

        #expect(block != nil)
    }

    @Test func theSheetOfAPeriodFestivalKeepsTheGoingTileAndHasNoWebsiteTile() {
        let detail = FestivalDetail(festival: periodFestival("p"), stages: [], performances: [])
        let sheet = FestivalSheet(
            detail: detail, artists: [], participants: Participants(friends: [], total: 5, isDemo: true),
            isGoing: false, invitation: nil, calendar: periodParis, now: periodNow)

        #expect(sheet.tiles == [.going(isOn: false), .directions])
        #expect(sheet.whoGoes != nil)
        #expect(sheet.dayCards.isEmpty)
    }
}

@Suite struct PeriodFestivalReminderTests {
    private let all = NotificationPreferences()

    private func plan(_ favorites: [Festival]) -> [FestivalReminder] {
        FestivalReminders.plan(favorites: favorites, preferences: all, now: periodNow, calendar: periodParis)
    }

    @Test func aPeriodFavoriteGetsNoReminder() {
        #expect(plan([periodFestival("p", .avantSaison), periodFestival("q", .apresSaison)]).isEmpty)
    }

    @Test func aPeriodFavoriteDoesNotStopTheDatedOnesFromGettingTheirs() {
        let result = plan([periodFestival("p"), dated("d", june2027)])

        #expect(Set(result.map(\.festivalId)) == ["d"])
        #expect(result.count == 2)
    }
}
