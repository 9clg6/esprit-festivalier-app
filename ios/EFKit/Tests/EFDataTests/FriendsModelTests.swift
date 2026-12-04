import Foundation
import Testing
import EFDomain
import EFData

// STORY-072, E18 « Amis » and the « Amis » row of E12 (UX, PRD FR-039, FR-046, FR-038, ADR-008 §3).
// Need: sections Demandes (accept, refuse), Mes amis (remove after a confirmation), Envoyées (cancel), Personnes
// bloquées (unblock; the friendship does not come back); E12 row « Amis » shows the number of requests waiting;
// empty states: no account (« Se connecter »), no profile (« Créer mon profil »), no friend (« Ajouter un ami »);
// error with a way out (retry); offline: last known list + banner, and actions answer « Pas de réseau. Réessaie
// plus tard. » without changing anything; `DemoCaption` only with demo data.
// Assumed API (EFData), the model of E18 which E12 also reads (one instance, `load()` refreshes the count):
//   @MainActor @Observable public final class FriendsModel {
//     public enum Screen: Equatable { case loading, signedOut, noProfile, noFriends, list, failed }
//     public init(service: any SocialService, isDemo: Bool)   // isDemo: the service is the simulated one
//     public private(set) var screen: Screen                  // .loading until `load()` ends
//     public private(set) var requests: [FriendRequest]       // Demandes
//     public private(set) var friends: [Friend]               // Mes amis
//     public private(set) var sent: [Person]                  // Envoyées
//     public private(set) var blocked: [SocialProfile]        // Personnes bloquées
//     public private(set) var isOffline: Bool                 // last known list shown + banner
//     public private(set) var message: String?                // last action's refusal, nil after a success
//     public private(set) var pendingPrompt: SocialPrompt?    // the confirmation being asked
//     public var pendingRequestCount: Int                     // E12; 0 unless the screen is .list or .noFriends
//     public var demoCaption: String?                         // non-nil only with demo data on a list that shows people
//     public func load() async                               // keeps the last good lists when it fails after a success
//     public func answer(_ request: FriendRequest, accept: Bool) async
//     public func askRemove(_ friend: Friend)                 // sets pendingPrompt (.removeFriend); changes nothing
//     public func confirmPrompt() async                       // does what the prompt asked
//     public func cancelPrompt()
//     public func cancelRequest(to id: SocialProfile.ID) async
//     public func unblock(_ id: SocialProfile.ID) async
//   }
// `.noFriends` means: a profile, and no friend, no request received, no request sent.

@MainActor
private func loaded(_ service: any SocialService, isDemo: Bool = true) async -> FriendsModel {
    let model = FriendsModel(service: service, isDemo: isDemo)
    await model.load()
    return model
}

@MainActor
@Suite struct FriendsModelScreenTests {
    @Test func theScreenIsLoadingUntilTheListArrives() async throws {
        let device = try await signedInDevice()

        #expect(FriendsModel(service: device.service, isDemo: true).screen == .loading)
    }

    @Test func withoutAnAccountTheScreenOffersToSignIn() async throws {
        let model = await loaded(signedOutDevice().service)

        #expect(model.screen == .signedOut)
        #expect(model.friends.isEmpty && model.requests.isEmpty)
    }

    @Test func withAnAccountButNoProfileTheScreenOffersToCreateOne() async throws {
        let model = await loaded(try await signedInDevice().service)

        #expect(model.screen == .noProfile)
    }

    @Test func aProfileShowsTheThreeFriendsAndTheRequestOfTheScenario() async throws {
        let (device, _) = try await deviceWithProfile()

        let model = await loaded(device.service)

        #expect(model.screen == .list)
        #expect(model.friends.count == 3)
        #expect(model.requests.count == 1)
        #expect(model.sent.isEmpty)
        #expect(model.blocked.isEmpty)
    }

    @Test func noFriendNoRequestShowsTheNoFriendState() async throws {
        let (device, _) = try await deviceWithProfile()
        for friend in try await device.service.friends() { try await device.service.removeFriend(friend.profile.id) }
        for request in try await device.service.requests().received {
            try await device.service.answer(request: request.id, accept: false)
        }

        let model = await loaded(device.service)

        #expect(model.screen == .noFriends)
    }

    @Test func aPendingRequestKeepsTheListEvenWithoutFriends() async throws {
        let (device, _) = try await deviceWithProfile()
        for friend in try await device.service.friends() { try await device.service.removeFriend(friend.profile.id) }

        let model = await loaded(device.service)

        #expect(model.screen == .list)
        #expect(model.requests.count == 1)
    }

    @Test func aFirstLoadWithoutNetworkFailsAndRetryWorks() async throws {
        let (device, _) = try await deviceWithProfile()
        let (service, network) = switchable(device)
        network.isOffline = true
        let model = await loaded(service)
        #expect(model.screen == .failed)

        network.isOffline = false
        await model.load()

        #expect(model.screen == .list)
        #expect(model.friends.count == 3)
    }

    @Test func goingOfflineKeepsTheLastListAndRaisesTheBanner() async throws {
        let (device, _) = try await deviceWithProfile()
        let (service, network) = switchable(device)
        let model = await loaded(service)
        #expect(!model.isOffline)

        network.isOffline = true
        await model.load()

        #expect(model.screen == .list)
        #expect(model.friends.count == 3)
        #expect(model.isOffline)
        network.isOffline = false
        await model.load()
        #expect(!model.isOffline)
    }

    // MARK: E12

    @Test func theProfileRowCountsTheRequestsWaiting() async throws {
        let (device, _) = try await deviceWithProfile()

        #expect(await loaded(device.service).pendingRequestCount == 1)
    }

    @Test func theCountIsZeroBeforeTheFirstLoadWithoutAccountAndWithoutProfile() async throws {
        let device = try await signedInDevice()
        #expect(FriendsModel(service: device.service, isDemo: true).pendingRequestCount == 0)
        #expect(await loaded(device.service).pendingRequestCount == 0)
        #expect(await loaded(signedOutDevice().service).pendingRequestCount == 0)
    }

    @Test func theCountDropsWhenIAnswerTheRequest() async throws {
        let (device, _) = try await deviceWithProfile()
        let model = await loaded(device.service)

        await model.answer(try #require(model.requests.first), accept: false)

        #expect(model.pendingRequestCount == 0)
    }

    // MARK: Demo caption

    @Test func theListSaysItsPeopleAreSimulatedWithDemoData() async throws {
        let (device, _) = try await deviceWithProfile()

        #expect(await loaded(device.service, isDemo: true).demoCaption == "Données de démonstration : ces amis sont simulés.")
    }

    @Test func withoutDemoDataThereIsNoCaption() async throws {
        let (device, _) = try await deviceWithProfile()

        #expect(await loaded(device.service, isDemo: false).demoCaption == nil)
    }

    @Test func noCaptionWhereNoSimulatedPersonShows() async throws {
        let device = try await signedInDevice()
        #expect(await loaded(signedOutDevice().service).demoCaption == nil)
        #expect(await loaded(device.service).demoCaption == nil)
        #expect(FriendsModel(service: device.service, isDemo: true).demoCaption == nil)
    }
}

@MainActor
@Suite struct FriendsModelActionTests {
    @Test func acceptingARequestMakesTheAskerAFriend() async throws {
        let (device, _) = try await deviceWithProfile()
        let model = await loaded(device.service)
        let request = try #require(model.requests.first)

        await model.answer(request, accept: true)

        #expect(model.requests.isEmpty)
        #expect(model.friends.map(\.profile.id).contains(request.from.id))
        #expect(try await isFriend(request.from.id, on: device))
    }

    @Test func refusingARequestRemovesItAndMakesNoFriend() async throws {
        let (device, _) = try await deviceWithProfile()
        let model = await loaded(device.service)
        let request = try #require(model.requests.first)

        await model.answer(request, accept: false)

        #expect(model.requests.isEmpty)
        #expect(!model.friends.map(\.profile.id).contains(request.from.id))
        #expect(!(try await isFriend(request.from.id, on: device)))
    }

    @Test func removingAFriendAsksFirstAndChangesNothingYet() async throws {
        let (device, _) = try await deviceWithProfile()
        let model = await loaded(device.service)
        let friend = try #require(model.friends.first)

        model.askRemove(friend)

        #expect(model.pendingPrompt == SocialPrompt.removeFriend(named: friend.profile.displayName))
        #expect(model.friends.count == 3)
        #expect(try await isFriend(friend.profile.id, on: device))
    }

    @Test func cancellingTheRemovalKeepsTheFriend() async throws {
        let (device, _) = try await deviceWithProfile()
        let model = await loaded(device.service)
        model.askRemove(try #require(model.friends.first))

        model.cancelPrompt()
        await model.confirmPrompt()

        #expect(model.pendingPrompt == nil)
        #expect(model.friends.count == 3)
    }

    @Test func confirmingTheRemovalRemovesTheFriendForGood() async throws {
        let (device, _) = try await deviceWithProfile()
        let model = await loaded(device.service)
        let friend = try #require(model.friends.first)
        model.askRemove(friend)

        await model.confirmPrompt()

        #expect(model.pendingPrompt == nil)
        #expect(!model.friends.map(\.profile.id).contains(friend.profile.id))
        #expect(!(try await isFriend(friend.profile.id, on: device)))
    }

    @Test func aSentRequestShowsInSentAndCanBeCancelled() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        try await device.service.requestFriend(.pseudo(try pseudo(other.pseudo)))
        let model = await loaded(device.service)
        #expect(model.sent.map(\.profile.id) == [other.id])

        await model.cancelRequest(to: other.id)

        #expect(model.sent.isEmpty)
        #expect(!(try await isRequested(other.id, on: device)))
    }

    @Test func aSimulatedFriendWhoAcceptsMovesFromSentToFriends() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        try await device.service.requestFriend(.pseudo(try pseudo(other.pseudo)))
        let model = await loaded(device.service)

        letTheFriendsAnswer(device)
        await model.load()

        #expect(model.sent.isEmpty)
        #expect(model.friends.map(\.profile.id).contains(other.id))
    }

    @Test func aRefusedRequestStaysSentForTheAuthor() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: false)
        try await device.service.requestFriend(.pseudo(try pseudo(other.pseudo)))
        let model = await loaded(device.service)

        letTheFriendsAnswer(device)
        await model.load()

        #expect(model.sent.map(\.profile.id) == [other.id])
    }

    @Test func blockedPeopleAreListedAndUnblockingDoesNotBringTheFriendshipBack() async throws {
        let (device, _) = try await deviceWithProfile()
        let friend = try #require(try await device.service.friends().first).profile
        try await device.service.setBlocked(true, friend.id)
        let model = await loaded(device.service)
        #expect(model.blocked.map(\.id) == [friend.id])
        #expect(!model.friends.map(\.profile.id).contains(friend.id))

        await model.unblock(friend.id)

        #expect(model.blocked.isEmpty)
        #expect(!model.friends.map(\.profile.id).contains(friend.id))
    }

    // MARK: Offline

    @Test func offlineAnAnswerSaysSoAndChangesNothing() async throws {
        let (device, _) = try await deviceWithProfile()
        let (service, network) = switchable(device)
        let model = await loaded(service)
        let request = try #require(model.requests.first)
        network.isOffline = true

        await model.answer(request, accept: true)

        #expect(model.message == offlineMessage)
        #expect(model.requests == [request])
        #expect(model.friends.count == 3)
    }

    @Test func offlineARemovalSaysSoAndKeepsTheFriend() async throws {
        let (device, _) = try await deviceWithProfile()
        let (service, network) = switchable(device)
        let model = await loaded(service)
        model.askRemove(try #require(model.friends.first))
        network.isOffline = true

        await model.confirmPrompt()

        #expect(model.message == offlineMessage)
        #expect(model.friends.count == 3)
    }

    @Test func theMessageGoesAwayAfterASuccessfulAction() async throws {
        let (device, _) = try await deviceWithProfile()
        let (service, network) = switchable(device)
        let model = await loaded(service)
        let request = try #require(model.requests.first)
        network.isOffline = true
        await model.answer(request, accept: false)

        network.isOffline = false
        await model.answer(request, accept: false)

        #expect(model.message == nil)
        #expect(model.requests.isEmpty)
    }
}
