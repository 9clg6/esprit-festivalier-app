import Foundation
import Testing
import EFDomain

// STORY-089 « Radar de potes », demo mode (docs/radar-de-potes-cadrage-2026-12-09.md §3, §4, §6; PRD FR-049).
// Need: "liste des amis détectés, chacun avec un niveau (tout près, proche, dans le coin) et une tendance. Le tri
// se fait par proximité. Un ami hors de portée affiche « vu il y a 4 min »"; "Pas de mètres affichés : des
// niveaux (tout près, proche, dans le coin, hors de portée) et une tendance (plus chaud, plus froid)"; "mode démo
// ... avec la mention « Données de démonstration »"; STORY-089: "VoiceOver (niveau annoncé)".
// Assumed API (EFDomain, pure, new file FriendRadar.swift):
//   public enum ProximityLevel: Sendable, Equatable, CaseIterable   // closest first
//     { case veryClose, close, nearby, outOfRange }
//     public var title: String   // "Tout près", "Proche", "Dans le coin", "Hors de portée"
//   public enum ProximityTrend: Sendable, Equatable { case warmer, colder, steady }
//     public var title: String   // "Plus chaud", "Plus froid", "Stable"
//   public struct RadarSighting: Sendable, Equatable {               // one reading of one friend
//     public init(friend: SocialProfile, level: ProximityLevel, at: Date)
//   }
//   public struct RadarEntry: Sendable, Equatable {
//     public let friend: SocialProfile
//     public let level: ProximityLevel                // from the latest reading
//     public let trend: ProximityTrend?               // latest vs the reading before; nil: one reading, or out of range
//     public let lastSeenText: String?                // only out of range: "vu il y a 4 min", "vu à l'instant"
//                                                     //   (< 1 min), "vu il y a 1 h" (>= 60 min)
//     public let accessibilityLabel: String           // "Lea, tout près, plus chaud" / "Karim, hors de portée, vu il y a 4 min"
//   }
//   public struct FriendRadar: Sendable, Equatable {
//     public let entries: [RadarEntry]                // sorted by proximity, then by name; out of range last, the most
//                                                     //   recently seen first
//     public let showsDemoData: Bool                  // isDemo and at least one entry: the caption goes on screen
//     public init(sightings: [RadarSighting], now: Date, isDemo: Bool)  // sightings in any order, several per friend
//     public static func demo(friends: [SocialProfile], now: Date) -> FriendRadar   // simulated readings
//   }
// Open questions (need silent): a friend never seen in range and out of range (assumed: no lastSeenText, not tested);
// the wording under one minute (assumed « vu à l'instant »).

private let now = socialNow

private func sighting(_ id: String, _ level: ProximityLevel, secondsAgo: Double = 0) -> RadarSighting {
    RadarSighting(friend: profile(id), level: level, at: now.addingTimeInterval(-secondsAgo))
}

private func radar(_ sightings: [RadarSighting], isDemo: Bool = false) -> FriendRadar {
    FriendRadar(sightings: sightings, now: now, isDemo: isDemo)
}

private func entry(_ id: String, in radar: FriendRadar) throws -> RadarEntry {
    try #require(radar.entries.first { $0.friend.id == id })
}

@Suite struct FriendRadarTests {
    // MARK: Levels, never meters

    @Test func theLevelsAreNamedInFrench() {
        #expect(ProximityLevel.veryClose.title == "Tout près")
        #expect(ProximityLevel.close.title == "Proche")
        #expect(ProximityLevel.nearby.title == "Dans le coin")
        #expect(ProximityLevel.outOfRange.title == "Hors de portée")
    }

    @Test func theTrendsAreNamedInFrench() {
        #expect(ProximityTrend.warmer.title == "Plus chaud")
        #expect(ProximityTrend.colder.title == "Plus froid")
        #expect(ProximityTrend.steady.title == "Stable")
    }

    @Test func noTextShowsMeters() throws {
        let radar = radar([sighting("lea", .veryClose), sighting("tom", .outOfRange, secondsAgo: 240)])
        for entry in radar.entries {
            let texts = [entry.level.title, entry.lastSeenText, entry.accessibilityLabel].compactMap { $0 }
            for text in texts { #expect(!text.contains(" m ") && !text.hasSuffix(" m") && !text.contains("mètre")) }
        }
    }

    // MARK: Latest reading

    @Test func theLatestReadingGivesTheLevelWhateverTheOrderGiven() throws {
        let radar = radar([sighting("lea", .close, secondsAgo: 5), sighting("lea", .nearby, secondsAgo: 60)])
        #expect(radar.entries.count == 1)
        #expect(try entry("lea", in: radar).level == .close)
    }

    // MARK: Trend

    @Test func aCloserReadingIsWarmer() throws {
        let radar = radar([sighting("lea", .nearby, secondsAgo: 30), sighting("lea", .close, secondsAgo: 0)])
        #expect(try entry("lea", in: radar).trend == .warmer)
    }

    @Test func aFartherReadingIsColder() throws {
        let radar = radar([sighting("lea", .veryClose, secondsAgo: 30), sighting("lea", .close, secondsAgo: 0)])
        #expect(try entry("lea", in: radar).trend == .colder)
    }

    @Test func theSameLevelTwiceIsSteady() throws {
        let radar = radar([sighting("lea", .close, secondsAgo: 30), sighting("lea", .close, secondsAgo: 0)])
        #expect(try entry("lea", in: radar).trend == .steady)
    }

    @Test func aSingleReadingHasNoTrendYet() throws {
        #expect(try entry("lea", in: radar([sighting("lea", .close)])).trend == nil)
    }

    @Test func eachFriendHasTheirOwnTrend() throws {
        let radar = radar([
            sighting("lea", .nearby, secondsAgo: 30), sighting("lea", .close),
            sighting("tom", .close, secondsAgo: 30), sighting("tom", .nearby)
        ])
        #expect(try entry("lea", in: radar).trend == .warmer)
        #expect(try entry("tom", in: radar).trend == .colder)
    }

    // MARK: Out of range: « vu il y a N min »

    @Test func aFriendOutOfRangeSaysWhenTheyWereLastSeenInRange() throws {
        let radar = radar([
            sighting("karim", .nearby, secondsAgo: 240), sighting("karim", .outOfRange, secondsAgo: 0)
        ])
        let karim = try entry("karim", in: radar)
        #expect(karim.level == .outOfRange)
        #expect(karim.lastSeenText == "vu il y a 4 min")
        #expect(karim.trend == nil)
    }

    @Test func lastSeenCountsFromTheLastReadingInRangeNotFromTheOutOfRangeOnes() throws {
        let radar = radar([
            sighting("karim", .close, secondsAgo: 720), sighting("karim", .outOfRange, secondsAgo: 300),
            sighting("karim", .outOfRange, secondsAgo: 0)
        ])
        #expect(try entry("karim", in: radar).lastSeenText == "vu il y a 12 min")
    }

    @Test func underAMinuteIsJustNow() throws {
        let radar = radar([sighting("karim", .close, secondsAgo: 20), sighting("karim", .outOfRange)])
        #expect(try entry("karim", in: radar).lastSeenText == "vu à l'instant")
    }

    @Test func anHourOrMoreIsShownInHours() throws {
        let radar = radar([sighting("karim", .close, secondsAgo: 3_700), sighting("karim", .outOfRange)])
        #expect(try entry("karim", in: radar).lastSeenText == "vu il y a 1 h")
    }

    @Test func aFriendInRangeHasNoLastSeen() throws {
        #expect(try entry("lea", in: radar([sighting("lea", .nearby)])).lastSeenText == nil)
    }

    // MARK: Sorting by proximity

    @Test func friendsAreSortedFromTheClosestToTheFarthest() {
        let radar = radar([
            sighting("noah", .nearby), sighting("karim", .outOfRange, secondsAgo: 0),
            sighting("tom", .close), sighting("lea", .veryClose)
        ])
        #expect(radar.entries.map(\.friend.id) == ["lea", "tom", "noah", "karim"])
    }

    @Test func friendsAtTheSameLevelAreSortedByName() {
        let radar = radar([sighting("tom", .close), sighting("lea", .close), sighting("ines", .close)])
        #expect(radar.entries.map(\.friend.id) == ["ines", "lea", "tom"])
    }

    @Test func outOfRangeFriendsComeLastTheMostRecentlySeenFirst() {
        let radar = radar([
            sighting("old", .close, secondsAgo: 900), sighting("old", .outOfRange),
            sighting("recent", .close, secondsAgo: 120), sighting("recent", .outOfRange),
            sighting("here", .nearby)
        ])
        #expect(radar.entries.map(\.friend.id) == ["here", "recent", "old"])
    }

    @Test func noSightingMeansNoEntry() {
        #expect(radar([]).entries.isEmpty)
    }

    // MARK: VoiceOver

    @Test func voiceOverReadsTheNameTheLevelAndTheTrend() throws {
        let radar = radar([sighting("lea", .nearby, secondsAgo: 30), sighting("lea", .veryClose)])
        #expect(try entry("lea", in: radar).accessibilityLabel == "Lea, tout près, plus chaud")
    }

    @Test func voiceOverReadsTheLevelAloneWithoutTrend() throws {
        #expect(try entry("lea", in: radar([sighting("lea", .close)])).accessibilityLabel == "Lea, proche")
    }

    @Test func voiceOverReadsWhenAnOutOfRangeFriendWasLastSeen() throws {
        let radar = radar([sighting("karim", .nearby, secondsAgo: 240), sighting("karim", .outOfRange)])
        #expect(try entry("karim", in: radar).accessibilityLabel == "Karim, hors de portée, vu il y a 4 min")
    }

    // MARK: Demo data

    @Test func demoReadingsAreMarkedAsDemoData() {
        let list = radar([sighting("lea", .close)], isDemo: true)
        #expect(list.showsDemoData)
        #expect(!radar([sighting("lea", .close)], isDemo: false).showsDemoData)
    }

    @Test func anEmptyDemoRadarHasNothingToCaption() {
        #expect(!radar([], isDemo: true).showsDemoData)
    }

    @Test func theDemoRadarShowsEachFriendOnceAndIsFlaggedAsDemo() {
        let friends = ["lea", "tom", "karim", "ines", "noah"].map(profile)
        let demo = FriendRadar.demo(friends: friends, now: now)
        #expect(demo.showsDemoData)
        #expect(Set(demo.entries.map(\.friend.id)) == Set(friends.map(\.id)))
        #expect(demo.entries.count == friends.count)
    }

    @Test func theDemoRadarOnlyDrawsLevelsFromTheKnownSet() {
        let friends = ["lea", "tom", "karim"].map(profile)
        let levels = FriendRadar.demo(friends: friends, now: now).entries.map(\.level)
        #expect(levels.allSatisfy(ProximityLevel.allCases.contains))
    }

    @Test func theDemoRadarOfThreeFriendsHasOneOutOfRangeWithALastSeen() {
        let friends = ["lea", "tom", "karim"].map(profile)
        let demo = FriendRadar.demo(friends: friends, now: now)
        #expect(demo.entries.count == 3)
        let farOnes = demo.entries.filter { $0.level == .outOfRange }
        #expect(!farOnes.isEmpty)
        for far in farOnes { #expect(far.lastSeenText?.hasPrefix("vu il y a") == true || far.lastSeenText == "vu à l'instant") }
    }

    @Test func theDemoRadarIsSortedByProximity() {
        let friends = ["lea", "tom", "karim", "ines", "noah"].map(profile)
        let levels = FriendRadar.demo(friends: friends, now: now).entries.map(\.level)
        #expect(levels == levels.sorted { ProximityLevel.allCases.firstIndex(of: $0)! < ProximityLevel.allCases.firstIndex(of: $1)! })
    }

    @Test func theDemoRadarIsTheSameForTheSameFriends() {
        let friends = ["lea", "tom", "karim", "ines"].map(profile)
        #expect(FriendRadar.demo(friends: friends, now: now) == FriendRadar.demo(friends: friends, now: now))
    }

    @Test func withoutFriendsTheDemoRadarIsEmpty() {
        let demo = FriendRadar.demo(friends: [], now: now)
        #expect(demo.entries.isEmpty)
        #expect(!demo.showsDemoData)
    }
}
