import Foundation
import Testing
import EFDomain
import EFData

// STORY-076, E21 « Inviter des amis » (UX E21, P9; PRD FR-044; ADR-008 rule 6).
// Need: a sheet « Inviter des amis », under which the festival name (« Hellfest ») shows, lists my friends; a friend who already goes is greyed with « y va », one I
// already invited with « invité »: neither can be ticked; a ticked friend can be unticked; the button reads « Inviter »
// (disabled at 0), « Inviter 1 ami », « Inviter 2 amis »; sending invites exactly the ticked friends, closes the sheet
// and says « Invitation envoyée »; under the button « Ils recevront « Léa t'invite : Hellfest » » with MY display name;
// no friend -> « Tu n'as pas encore d'amis » + « Ajouter un ami »; every friend goes or is invited -> « Tous tes amis y
// vont ou sont déjà invités »; offline -> « Pas de réseau. Réessaie plus tard. », nothing sent, nothing queued, ticks
// kept; error -> a way out (a later `load()` works); `DemoCaption` on simulated data. A blocked friend is not listed.
// No article before the festival name anywhere (« au » breaks for « Les Vieilles Charrues », « Eurockéennes »).
// Demo friends (ADR-008 §5): Léa (goes to hellfest, vieilles-charrues), Tom (vieilles-charrues, francofolies), Noah
// (francofolies, eurockeennes); nobody goes to trans-musicales. My display name is « Léa » in `deviceWithProfile`, so the
// friend named Léa is demo-user-01 and I am `me.profile`: the footer is checked against `me.profile.displayName`.
// Assumed API (EFData):
//   @MainActor @Observable public final class InviteModel {
//     public enum Screen: Equatable { case loading, list, noFriends, nobodyToInvite, failed }
//     public enum Availability: Equatable { case available, alreadyGoing, alreadyInvited }
//     public struct Row: Equatable, Identifiable {
//       public let profile: SocialProfile; public let availability: Availability
//       public var id: SocialProfile.ID                       // the profile's
//       public var statusText: String?                        // "y va", "invité"; nil when available
//     }
//     public init(service: any SocialService, festival: Festival, isDemo: Bool)
//     public private(set) var screen: Screen                  // .loading until `load()` ends
//     public private(set) var rows: [Row]                     // every friend, available or not (in `friends()` order)
//     public private(set) var selected: Set<SocialProfile.ID> // only ever available friends
//     public private(set) var message: String?                // offline refusal, nil after a success
//     public private(set) var confirmation: String?           // "Invitation envoyée" once sent
//     public private(set) var isDone: Bool                    // the sheet closes (after a send)
//     public var title: String                                // "Inviter des amis"; the same for every festival
//     public var subtitle: String                             // the festival name: "Hellfest"
//     public var footer: String?                              // "Ils recevront « Léa t'invite : Hellfest »."; nil until loaded
//     public var sendTitle: String                            // "Inviter", "Inviter 1 ami", "Inviter 2 amis"
//     public var canSend: Bool                                // at least one ticked friend
//     public var emptyMessage: String?, emptyActionTitle: String?   // .noFriends, .nobodyToInvite; the action only for .noFriends
//     public var demoCaption: String?                         // contains "Données de démonstration"; only with isDemo and a list
//     public func load() async
//     public func toggle(_ id: SocialProfile.ID)              // ticks or unticks an available friend; nothing for a greyed one
//     public func send() async                                // invites the ticked friends (all or nothing); no-op at 0
//   }

private func catalog(_ id: String) async throws -> Festival {
    try #require(try await MockFestivalSource().festivals(updatedSince: nil).first { $0.id == id })
}

@MainActor
private func sheet(
    _ device: Device, festival id: String = myFestival, isDemo: Bool = true, service: (any SocialService)? = nil
) async throws -> InviteModel {
    let model = InviteModel(service: service ?? device.service, festival: try await catalog(id), isDemo: isDemo)
    await model.load()
    return model
}

@MainActor
private func row(_ name: String, in model: InviteModel) throws -> InviteModel.Row {
    try #require(model.rows.first { $0.profile.displayName == name })
}

@MainActor
@Suite struct InviteModelTests {
    @Test func theSheetIsNamedAfterTheFestival() async throws {
        let device = try await deviceGoingToMyFestival()
        let hellfest = InviteModel(service: device.service, festival: try await catalog("hellfest"), isDemo: true)

        #expect(hellfest.title == "Inviter des amis")
        #expect(hellfest.subtitle == "Hellfest")
    }

    @Test func aPluralNameGetsNoArticleInTitleSubtitleNorFooter() async throws {
        let (device, me) = try await deviceWithProfile()
        try await device.service.setGoing(true, festival: "vieilles-charrues")

        let model = try await sheet(device, festival: "vieilles-charrues")

        #expect(model.title == "Inviter des amis")
        #expect(model.subtitle == "Les Vieilles Charrues")
        #expect(model.footer == "Ils recevront « \(me.profile.displayName) t'invite : Les Vieilles Charrues ».")
        #expect(![model.title, model.subtitle, model.footer ?? ""].contains { $0.contains(" au ") || $0.contains(" aux ") })
    }

    @Test func allMyFriendsAreOfferedWhenNoneGoesNorIsInvited() async throws {
        let device = try await deviceGoingToMyFestival()

        let model = try await sheet(device)

        #expect(model.screen == .list)
        let names: [String] = model.rows.map(\.profile.displayName).sorted()
        #expect(names == ["Léa", "Noah", "Tom"])
        #expect(model.rows.allSatisfy { $0.availability == .available })
        #expect(model.rows.allSatisfy { $0.statusText == nil })
    }

    @Test func aFriendWhoAlreadyGoesIsGreyedWithYVa() async throws {
        let (device, _) = try await deviceWithProfile()
        try await device.service.setGoing(true, festival: "hellfest")

        let model = try await sheet(device, festival: "hellfest")

        let lea = try row("Léa", in: model)
        #expect(lea.availability == .alreadyGoing)
        #expect(lea.statusText == "y va")
        #expect(try row("Tom", in: model).availability == .available)
    }

    @Test func aFriendIAlreadyInvitedIsGreyedWithInvite() async throws {
        let device = try await deviceGoingToMyFestival()
        try await device.service.invite(["demo-user-02"], to: myFestival)

        let model = try await sheet(device)

        let tom = try row("Tom", in: model)
        #expect(tom.availability == .alreadyInvited)
        #expect(tom.statusText == "invité")
        #expect(try row("Noah", in: model).availability == .available)
    }

    @Test func aBlockedFriendIsNotListed() async throws {
        let device = try await deviceGoingToMyFestival()
        try await device.service.setBlocked(true, "demo-user-02")

        let model = try await sheet(device)

        #expect(model.rows.map(\.profile.displayName).sorted() == ["Léa", "Noah"])
    }

    // MARK: Ticking

    @Test func nothingIsTickedAtFirstAndTheButtonIsDisabled() async throws {
        let model = try await sheet(deviceGoingToMyFestival())

        #expect(model.selected.isEmpty)
        #expect(model.sendTitle == "Inviter")
        #expect(!model.canSend)
    }

    @Test func tickingAFriendEnablesTheButtonAndCountsInTheSingular() async throws {
        let model = try await sheet(deviceGoingToMyFestival())

        model.toggle("demo-user-02")

        #expect(model.selected == ["demo-user-02"])
        #expect(model.sendTitle == "Inviter 1 ami")
        #expect(model.canSend)
    }

    @Test func tickingTwoFriendsCountsInThePlural() async throws {
        let model = try await sheet(deviceGoingToMyFestival())

        model.toggle("demo-user-02")
        model.toggle("demo-user-04")

        #expect(model.sendTitle == "Inviter 2 amis")
    }

    @Test func tickingAgainUnticks() async throws {
        let model = try await sheet(deviceGoingToMyFestival())
        model.toggle("demo-user-02")

        model.toggle("demo-user-02")

        #expect(model.selected.isEmpty)
        #expect(!model.canSend)
    }

    @Test func aGreyedFriendCannotBeTicked() async throws {
        let (device, _) = try await deviceWithProfile()
        try await device.service.setGoing(true, festival: "hellfest")
        let model = try await sheet(device, festival: "hellfest")

        model.toggle("demo-user-01")

        #expect(model.selected.isEmpty)
        #expect(!model.canSend)
    }

    @Test func aPersonWhoIsNotMyFriendCannotBeTicked() async throws {
        let model = try await sheet(deviceGoingToMyFestival())

        model.toggle("demo-user-03")

        #expect(model.selected.isEmpty)
    }

    // MARK: Sending

    @Test func sendingInvitesExactlyTheTickedFriendsToThisFestival() async throws {
        let device = try await deviceGoingToMyFestival()
        let model = try await sheet(device)
        model.toggle("demo-user-02")
        model.toggle("demo-user-04")

        await model.send()

        let sent = try await pendingSent(on: device, festival: myFestival)
        #expect(Set(sent.map(\.to.id)) == ["demo-user-02", "demo-user-04"])
        #expect(try await pendingSent(on: device).count == 2)
    }

    @Test func afterSendingTheSheetClosesWithAShortMessage() async throws {
        let model = try await sheet(deviceGoingToMyFestival())
        model.toggle("demo-user-02")

        await model.send()

        #expect(model.isDone)
        #expect(model.confirmation == "Invitation envoyée")
        #expect(model.message == nil)
    }

    @Test func sendingWithNobodyTickedDoesNothing() async throws {
        let device = try await deviceGoingToMyFestival()
        let model = try await sheet(device)

        await model.send()

        #expect(!model.isDone)
        #expect(try await pendingSent(on: device).isEmpty)
    }

    @Test func theFooterTellsWhatTheyWillReadWithMyName() async throws {
        let (device, me) = try await deviceWithProfile()
        try await device.service.setGoing(true, festival: "hellfest")

        let model = try await sheet(device, festival: "hellfest")

        #expect(model.footer == "Ils recevront « \(me.profile.displayName) t'invite : Hellfest ».")
    }

    // MARK: Offline and error

    @Test func offlineSendingSaysSoSendsNothingAndKeepsTheTicks() async throws {
        let device = try await deviceGoingToMyFestival()
        let (service, network) = switchable(device)
        let model = try await sheet(device, service: service)
        model.toggle("demo-user-02")
        network.isOffline = true

        await model.send()

        #expect(model.message == offlineMessage)
        #expect(!model.isDone)
        #expect(model.confirmation == nil)
        #expect(model.selected == ["demo-user-02"])
        network.isOffline = false
        #expect(try await pendingSent(on: device).isEmpty)
    }

    @Test func sendingAgainOnceOnlineWorksAndClearsTheMessage() async throws {
        let device = try await deviceGoingToMyFestival()
        let (service, network) = switchable(device)
        let model = try await sheet(device, service: service)
        model.toggle("demo-user-02")
        network.isOffline = true
        await model.send()
        network.isOffline = false

        await model.send()

        #expect(model.message == nil)
        #expect(model.isDone)
        #expect(try await pendingSent(on: device).count == 1)
    }

    @Test func failingToLoadShowsTheErrorAndALaterLoadRecovers() async throws {
        let device = try await deviceGoingToMyFestival()
        let (service, network) = switchable(device)
        network.isOffline = true

        let model = try await sheet(device, service: service)
        #expect(model.screen == .failed)

        network.isOffline = false
        await model.load()
        #expect(model.screen == .list)
    }

    // MARK: Empty states

    @Test func withoutFriendsTheSheetInvitesToAddOne() async throws {
        let device = try await deviceGoingToMyFestival()
        for friend in try await device.service.friends() { try await device.service.removeFriend(friend.profile.id) }

        let model = try await sheet(device)

        #expect(model.screen == .noFriends)
        #expect(model.emptyMessage == "Tu n'as pas encore d'amis")
        #expect(model.emptyActionTitle == "Ajouter un ami")
        #expect(!model.canSend)
    }

    @Test func whenEveryFriendGoesOrIsInvitedTheSheetSaysSo() async throws {
        let device = try await deviceGoingToMyFestival()
        try await device.service.invite(["demo-user-01", "demo-user-02", "demo-user-04"], to: myFestival)

        let model = try await sheet(device)

        #expect(model.screen == .nobodyToInvite)
        #expect(model.emptyMessage == "Tous tes amis y vont ou sont déjà invités")
        #expect(model.emptyActionTitle == nil)
        #expect(!model.canSend)
    }

    @Test func aListHasNoEmptyMessage() async throws {
        let model = try await sheet(deviceGoingToMyFestival())

        #expect(model.emptyMessage == nil && model.emptyActionTitle == nil)
    }

    // MARK: Demo data

    @Test func theDemoCaptionShowsOnSimulatedFriendsOnly() async throws {
        let device = try await deviceGoingToMyFestival()

        #expect(try await sheet(device, isDemo: true).demoCaption?.contains("Données de démonstration") == true)
        #expect(try await sheet(device, isDemo: false).demoCaption == nil)
    }
}
