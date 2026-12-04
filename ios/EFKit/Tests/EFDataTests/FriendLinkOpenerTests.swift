import Foundation
import Testing
import EFDomain
import EFData

// STORY-074, opening a friend link (PRD FR-040; UX navigation "Lien d'ami", E20 table « Moi (mon propre lien) », « Lien
// invalide »; architecture line 1101: `onOpenURL` in `RootView`, read by `FriendLink`, Amis tab, E20).
// Need: the camera of the iPhone or a tapped link opens the app on the person's sheet (E20) in the Amis tab:
//   - someone else's valid link: their sheet, by relation (can request, request sent, request received, friend);
//   - a blocked person's link, an unknown code, a code reset since: « Ce lien n'est plus valable » (never says why);
//   - my own link: the sheet with no action and « C'est ton lien. »;
//   - signed out, or no profile yet: the prompt for that (sign in, create a profile), and the link is not lost: once
//     the account is there, `resume()` opens it;
//   - offline: refused with « Pas de réseau. Réessaie plus tard. », `resume()` retries;
//   - a request made from that sheet leaves `via` the link: `requestFriend(.code(<the link's code>))`.
//   - any other URL is not ours: `open` answers false and shows nothing, so the app can route it elsewhere.
// Where it lives: the app target has no unit tests, so the logic is in EFData; `RootView.onOpenURL` calls `open` and
// selects the Amis tab when it answers true.
// Assumed API (EFData):
//   @MainActor @Observable public final class FriendLinkOpener {
//     public enum Outcome: Equatable { case person, mine, invalid, signedOut, noProfile, offline, failed }
//     public init(service: any SocialService, isDemo: Bool)
//     public private(set) var outcome: Outcome?             // nil: nothing opened
//     public private(set) var sheet: PersonSheetModel?       // set for .person and .mine
//     public private(set) var notice: String?                // .mine « C'est ton lien. », .invalid « Ce lien n'est plus valable »,
//                                                            // .offline the offline text
//     @discardableResult public func open(_ url: URL) async -> Bool  // false: not a friend link
//     public func resume() async                              // opens the last friend link again; no-op without one
//     public func dismiss()                                   // outcome, sheet and notice back to nil; forgets the link
//   }
//   PersonSheetModel.init(service:person:isDemo:linkCode: String? = nil): with a code, `.requestFriend` calls
//     `requestFriend(.code(linkCode))` instead of `.pseudo`.

@MainActor
@Suite struct FriendLinkOpenerTests {
    private func opener(_ device: Device) -> (FriendLinkOpener, OfflineSwitch) {
        let (service, network) = switchable(device)
        return (FriendLinkOpener(service: service, isDemo: true), network)
    }

    private func url(_ code: String) -> URL { URL(string: "espritfestivalier://ami/\(code)")! }

    // MARK: someone else's link

    @Test func aStrangersLinkOpensTheirSheetWithRequestFriend() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        let (opener, _) = opener(device)

        let handled = await opener.open(url(other.friendCode))

        #expect(handled)
        #expect(opener.outcome == .person)
        let sheet = try #require(opener.sheet)
        #expect(sheet.person.profile.id == other.id)
        #expect(sheet.person.profile.displayName == other.displayName)
        #expect(sheet.person.relation == .none)
        #expect(sheet.actions == [.requestFriend])
        #expect(opener.notice == nil)
    }

    @Test func aFriendsLinkOpensTheirSheetAsAFriend() async throws {
        let (device, _) = try await deviceWithProfile()
        let friend = try #require(try await device.service.friends().first)
        let code = try #require(try demoPeople().first { $0.id == friend.profile.id }).friendCode
        let (opener, _) = opener(device)

        await opener.open(url(code))

        #expect(opener.outcome == .person)
        #expect(opener.sheet?.person.relation == .friend)
        #expect(opener.sheet?.actions == [])
    }

    @Test func theLinkOfSomeoneWhoAskedMeOffersAcceptAndRefuse() async throws {
        let (device, _) = try await deviceWithProfile()
        let asker = try #require(try await device.service.requests().received.first)
        let code = try #require(try demoPeople().first { $0.id == asker.from.id }).friendCode
        let (opener, _) = opener(device)

        await opener.open(url(code))

        #expect(opener.sheet?.person.relation == .requestReceived)
        #expect(opener.sheet?.actions == [.accept, .refuse])
    }

    @Test func theLinkOfSomeoneIAlreadyAskedShowsTheRequestSent() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: false)
        try await device.service.requestFriend(.code(other.friendCode))
        let (opener, _) = opener(device)

        await opener.open(url(other.friendCode))

        #expect(opener.sheet?.person.relation == .requestSent)
        #expect(opener.sheet?.actions == [.requestSent, .cancelRequest])
    }

    @Test func aRequestFromTheSheetLeavesViaTheLink() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        let (opener, network) = opener(device)
        await opener.open(url(other.friendCode))
        let sheet = try #require(opener.sheet)

        await sheet.perform(.requestFriend)

        #expect(network.requestedTargets == [.code(other.friendCode)])
        #expect(sheet.person.relation == .requestSent)
        #expect(try await isRequested(other.id, on: device))
    }

    @Test func aRequestFromTheSheetOfAnotherEntryStillGoesByPseudo() async throws {
        // Not through a link: E19 and E21 build the sheet without a link code, as before STORY-074.
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        let (service, network) = switchable(device)
        let profile = try #require(try await service.search(pseudoPrefix: other.pseudo).first).profile
        let sheet = PersonSheetModel(service: service, person: Person(profile: profile, relation: .none), isDemo: true)

        await sheet.perform(.requestFriend)

        #expect(network.requestedTargets == [.pseudo(try pseudo(other.pseudo))])
    }

    // MARK: my own link

    @Test func myOwnLinkSaysItIsMineAndOffersNothing() async throws {
        let (device, me) = try await deviceWithProfile()
        let (opener, network) = opener(device)

        await opener.open(url(me.friendCode))

        #expect(opener.outcome == .mine)
        #expect(opener.notice == "C'est ton lien.")
        #expect(opener.sheet?.person.relation == .me)
        #expect(opener.sheet?.actions == [])
        #expect(opener.sheet?.notice == "C'est ton lien.")
        #expect(network.requestedTargets.isEmpty)
    }

    // MARK: a link that does not work

    @Test func anUnknownCodeIsNoLongerValid() async throws {
        let (device, _) = try await deviceWithProfile()
        let (opener, _) = opener(device)

        let handled = await opener.open(url("ZZZZ9999"))

        #expect(handled, "it is a friend link, a dead one: the Amis tab opens on the message")
        #expect(opener.outcome == .invalid)
        #expect(opener.notice == "Ce lien n'est plus valable")
        #expect(opener.sheet == nil)
    }

    @Test func myOldLinkAfterAResetIsNoLongerValid() async throws {
        let (device, me) = try await deviceWithProfile()
        let reset = try await device.service.resetFriendCode()
        let (opener, _) = opener(device)

        await opener.open(url(me.friendCode))
        #expect(opener.outcome == .invalid)
        #expect(opener.notice == "Ce lien n'est plus valable")

        opener.dismiss()
        await opener.open(url(reset.friendCode))
        #expect(opener.outcome == .mine)
    }

    @Test func aBlockedPersonsLinkLooksLikeADeadLink() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        try await device.service.setBlocked(true, other.id)
        let (opener, _) = opener(device)

        await opener.open(url(other.friendCode))

        #expect(opener.outcome == .invalid, "never tells that the person is blocked, or exists")
        #expect(opener.notice == "Ce lien n'est plus valable")
        #expect(opener.sheet == nil)
    }

    @Test func aMalformedFriendLinkIsADeadLink() async throws {
        let (device, _) = try await deviceWithProfile()
        let (opener, _) = opener(device)

        let handled = await opener.open(URL(string: "espritfestivalier://ami/")!)

        #expect(handled, "it asks for the friend screen: the message is shown there")
        #expect(opener.outcome == .invalid)
    }

    @Test func anotherURLIsNotOursAndShowsNothing() async throws {
        let (device, _) = try await deviceWithProfile()
        let (opener, _) = opener(device)

        for text in [
            "https://esprit-festivalier.fr/festival/hellfest/", "espritfestivalier://festival/hellfest",
            "mailto:lea@example.org"
        ] {
            let handled = await opener.open(URL(string: text)!)
            #expect(!handled, "\(text)")
        }

        #expect(opener.outcome == nil)
        #expect(opener.sheet == nil)
        #expect(opener.notice == nil)
    }

    // MARK: no account yet

    @Test func signedOutTheLinkAsksToSignIn() async throws {
        let (opener, _) = opener(signedOutDevice())

        let handled = await opener.open(url("DEMO0001"))

        #expect(handled)
        #expect(opener.outcome == .signedOut)
        #expect(opener.sheet == nil)
    }

    @Test func withoutAProfileTheLinkAsksToCreateOne() async throws {
        let (opener, _) = opener(try await signedInDevice())

        await opener.open(url("DEMO0001"))

        #expect(opener.outcome == .noProfile)
        #expect(opener.sheet == nil)
    }

    @Test func theLinkIsNotLostWhenTheAccountIsMade() async throws {
        let device = try await signedInDevice()
        let (opener, _) = opener(device)
        await opener.open(url("DEMO0003"))
        #expect(opener.outcome == .noProfile)

        _ = try await device.service.saveProfile(pseudo: try pseudo(myPseudo), displayName: "Léa")
        await opener.resume()

        #expect(opener.outcome == .person)
        #expect(opener.sheet?.person.profile.id == "demo-user-03")
    }

    @Test func resumingWithoutAnyLinkDoesNothing() async throws {
        let (device, _) = try await deviceWithProfile()
        let (opener, _) = opener(device)

        await opener.resume()

        #expect(opener.outcome == nil)
        #expect(opener.sheet == nil)
    }

    // MARK: offline, dismiss

    @Test func offlineTheLinkIsRefusedAndRetriedLater() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        let (opener, network) = opener(device)
        network.isOffline = true

        let handled = await opener.open(url(other.friendCode))

        #expect(handled)
        #expect(opener.outcome == .offline)
        #expect(opener.notice == offlineMessage)
        #expect(opener.sheet == nil)

        network.isOffline = false
        await opener.resume()
        #expect(opener.outcome == .person)
        #expect(opener.sheet?.person.profile.id == other.id)
        #expect(opener.notice == nil)
    }

    @Test func dismissingForgetsTheLink() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        let (opener, _) = opener(device)
        await opener.open(url(other.friendCode))

        opener.dismiss()
        await opener.resume()

        #expect(opener.outcome == nil)
        #expect(opener.sheet == nil)
        #expect(opener.notice == nil)
    }

    @Test func aSecondLinkReplacesTheFirst() async throws {
        let (device, me) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        let (opener, _) = opener(device)
        await opener.open(url(other.friendCode))

        await opener.open(url(me.friendCode))

        #expect(opener.outcome == .mine)
        #expect(opener.sheet?.person.relation == .me)
    }
}
