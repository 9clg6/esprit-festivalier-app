import Foundation
import Testing
import EFDomain
import EFData

// STORY-075, E17 "Participants" (UX E17, PRD FR-043, ADR-008 §3 rules 5 and 10).
// Need: the total (same forms as E5), « Tu y vas ✓ » if I go, « TES AMIS (2) » by name, then « ET 125 AUTRES
// FESTIVALIERS » with no name (the others = total - named friends - me), « Données de démonstration » on demo data.
// States: skeleton while loading; error -> « Réessayer » (a later `load()` works); offline -> last known list +
// banner. Empty: no account -> « Connecte-toi pour voir tes amis qui y vont » (+ « Se connecter »); no friend going
// -> « Aucun de tes amis n'y va encore ». A blocked person or a removed friend is never named.
// Demo scenario (social-demo.json + ADR-008 §5): friends Léa (demo-user-01), Tom (02), Noah (04). Léa and Tom go to
// vieilles-charrues, Léa to hellfest, Tom and Noah to francofolies, Noah to eurockeennes; nobody to trans-musicales.
// Assumed API (EFData), same shape as `FriendsModel`; headings are written in sentence case (the screen uppercases):
//   @MainActor @Observable public final class ParticipantsModel {
//     public enum Screen: Equatable { case loading, list, noFriends, signedOut, noProfile, failed }
//     public init(service: any SocialService, festival: Festival.ID, isDemo: Bool)
//     public private(set) var screen: Screen            // .loading until `load()` ends
//     public private(set) var friends: [SocialProfile]  // my friends who go, as the service names them
//     public private(set) var totalText: String?       // the E5 forms: "128 y vont", "1 personne y va", "Tu y vas", "1,2 k y vont"; nil: no total
//     public private(set) var goingLine: String?        // "Tu y vas ✓" when I go, else nil
//     public private(set) var friendsTitle: String?     // "Tes amis (2)"; nil without friends
//     public private(set) var othersText: String?       // "et 125 autres festivaliers"; nil when there are none
//     public private(set) var emptyMessage: String?     // the empty-state sentence (.signedOut, .noFriends), else nil
//     public private(set) var isOffline: Bool           // last known list shown + banner
//     public var demoCaption: String?                   // contains "Données de démonstration"; only with isDemo and a screen that shows a total
//     public func load() async                         // keeps the last good state when it fails after a success
//   }
// Open questions: the no-profile sentence is not in the UX (only the screen is checked); « Tu y vas ✓ » when I
// am the only one (the total already says « Tu y vas »); the error state keeping the total E5 already knew.

private let vieillesCharrues = "vieilles-charrues"

@MainActor
private func loaded(
    _ service: any SocialService, festival: String = vieillesCharrues, isDemo: Bool = true
) async -> ParticipantsModel {
    let model = ParticipantsModel(service: service, festival: festival, isDemo: isDemo)
    await model.load()
    return model
}

private func festival(_ id: String) -> Festival {
    let end = try! Date("2027-12-31T23:00:00+01:00", strategy: .iso8601)
    return Festival(
        id: id, name: id, city: "Rennes", latitude: 48.11, longitude: -1.68, startDate: end, endDate: end,
        website: URL(string: "https://example.org")!, description: "")
}

/// What E5 shows as the total for these participants: E17 must say the same.
private func e5Total(_ participants: Participants, going: Bool) -> String? {
    GoingBlock(festival: festival("x"), isGoing: going, participants: participants, now: .distantPast)?.totalText
}

@MainActor
@Suite struct ParticipantsModelTests {
    @Test func theScreenIsLoadingUntilTheListArrives() async throws {
        let device = try await signedInDevice()

        let model = ParticipantsModel(service: device.service, festival: vieillesCharrues, isDemo: true)

        #expect(model.screen == .loading)
        #expect(model.friends.isEmpty && model.totalText == nil && model.demoCaption == nil)
    }

    @Test func myFriendsWhoGoAreNamedInOrderUnderAHeadingWithTheirNumber() async throws {
        let (device, _) = try await deviceWithProfile()

        let model = await loaded(device.service)

        #expect(model.screen == .list)
        #expect(model.friends.map(\.displayName) == ["Léa", "Tom"])
        #expect(model.friendsTitle == "Tes amis (2)")
    }

    @Test func theTotalReadsLikeOnTheFestivalSheet() async throws {
        let (device, _) = try await deviceWithProfile()
        let participants = try await device.service.participants(of: vieillesCharrues)

        let model = await loaded(device.service)

        #expect(model.totalText == e5Total(participants, going: false))
        #expect(model.totalText?.contains("y vont") == true)
    }

    @Test func theOthersAreCountedWithoutNamingAnyone() async throws {
        let (device, _) = try await deviceWithProfile()
        let total = try #require(try await device.service.participants(of: vieillesCharrues).total)

        let model = await loaded(device.service)

        #expect(model.othersText == "et \(total - 2) autres festivaliers")
    }

    @Test func whenIGoIAmToldSoAndNotCountedAmongTheOthers() async throws {
        let (device, _) = try await deviceWithProfile()
        try await device.service.setGoing(true, festival: vieillesCharrues)
        let total = try #require(try await device.service.participants(of: vieillesCharrues).total)

        let model = await loaded(device.service)

        #expect(model.goingLine == "Tu y vas ✓")
        #expect(model.othersText == "et \(total - 3) autres festivaliers")
    }

    @Test func whenIDoNotGoThereIsNoGoingLine() async throws {
        let (device, _) = try await deviceWithProfile()

        #expect(await loaded(device.service).goingLine == nil)
    }

    @Test func aBlockedFriendIsNeverNamed() async throws {
        let (device, _) = try await deviceWithProfile()
        try await device.service.setBlocked(true, "demo-user-01")

        let model = await loaded(device.service)

        #expect(model.friends.map(\.displayName) == ["Tom"])
        #expect(model.friendsTitle == "Tes amis (1)")
    }

    @Test func aRemovedFriendIsNoLongerNamed() async throws {
        let (device, _) = try await deviceWithProfile()
        try await device.service.removeFriend("demo-user-02")

        #expect(await loaded(device.service).friends.map(\.displayName) == ["Léa"])
    }

    // MARK: Empty states

    @Test func noFriendGoingShowsTheTotalAndTheEmptyMessage() async throws {
        let (device, _) = try await deviceWithProfile()

        let model = await loaded(device.service, festival: "trans-musicales")

        #expect(model.screen == .noFriends)
        #expect(model.friends.isEmpty && model.friendsTitle == nil)
        #expect(model.emptyMessage == "Aucun de tes amis n'y va encore")
        #expect(model.totalText != nil)
    }

    @Test func withoutAnAccountTheTotalStaysAndTheMessageOffersToSignIn() async throws {
        let model = await loaded(signedOutDevice().service)

        #expect(model.screen == .signedOut)
        #expect(model.emptyMessage == "Connecte-toi pour voir tes amis qui y vont")
        #expect(model.totalText != nil)
        #expect(model.friends.isEmpty)
    }

    @Test func withAnAccountButNoProfileNoFriendIsNamedEither() async throws {
        let model = await loaded(try await signedInDevice().service)

        #expect(model.screen == .noProfile)
        #expect(model.emptyMessage != nil)
        #expect(model.friends.isEmpty && model.totalText != nil)
    }

    @Test func aListScreenHasNoEmptyMessage() async throws {
        let (device, _) = try await deviceWithProfile()

        #expect(await loaded(device.service).emptyMessage == nil)
    }

    // MARK: Error and offline

    @Test func aFirstLoadWithoutNetworkFailsAndRetryWorks() async throws {
        let (device, _) = try await deviceWithProfile()
        let (service, network) = switchable(device)
        network.isOffline = true
        let model = await loaded(service)
        #expect(model.screen == .failed)

        network.isOffline = false
        await model.load()

        #expect(model.screen == .list)
        #expect(model.friends.count == 2)
    }

    @Test func goingOfflineKeepsTheLastListAndRaisesTheBanner() async throws {
        let (device, _) = try await deviceWithProfile()
        let (service, network) = switchable(device)
        let model = await loaded(service)
        #expect(!model.isOffline)

        network.isOffline = true
        await model.load()

        #expect(model.screen == .list)
        #expect(model.friends.map(\.displayName) == ["Léa", "Tom"])
        #expect(model.isOffline)
        network.isOffline = false
        await model.load()
        #expect(!model.isOffline)
    }

    // MARK: Demo data

    @Test func demoDataCarriesTheCaptionOnEveryScreenThatShowsATotal() async throws {
        let (device, _) = try await deviceWithProfile()

        for model in [
            await loaded(device.service), await loaded(device.service, festival: "trans-musicales"),
            await loaded(signedOutDevice().service)
        ] {
            #expect(model.demoCaption?.contains("Données de démonstration") == true)
        }
    }

    @Test func noCaptionWithoutDemoDataOrBeforeAnythingIsShown() async throws {
        let (device, _) = try await deviceWithProfile()
        let (service, network) = switchable(device)
        network.isOffline = true

        #expect(await loaded(device.service, isDemo: false).demoCaption == nil)
        #expect(await loaded(service).demoCaption == nil)
    }
}

// STORY-084 (decision of 2026-12-04): E17 reassures about privacy with « Seuls tes amis voient ton nom. »
// Assumed API: `public var privacyLine: String?` on ParticipantsModel; set on the screens that list participants
// (.list and .noFriends), nil while loading and on a failure. Open question: signedOut / noProfile (not specified).
@MainActor
@Suite struct ParticipantsPrivacyLineTests {
    @Test func theListScreenSaysOnlyFriendsSeeMyName() async throws {
        let (device, _) = try await deviceWithProfile()

        let model = await loaded(device.service)

        #expect(model.screen == .list)
        #expect(model.privacyLine == "Seuls tes amis voient ton nom.")
    }

    @Test func theNoFriendsScreenSaysItToo() async throws {
        let (device, _) = try await deviceWithProfile()

        let model = await loaded(device.service, festival: "trans-musicales")

        #expect(model.screen == .noFriends)
        #expect(model.privacyLine == "Seuls tes amis voient ton nom.")
    }

    @Test func nothingIsSaidWhileLoading() async throws {
        let device = try await signedInDevice()

        let model = ParticipantsModel(service: device.service, festival: vieillesCharrues, isDemo: true)

        #expect(model.privacyLine == nil)
    }
}
