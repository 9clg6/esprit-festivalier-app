import Foundation
import Testing
import EFDomain
import EFData

// STORY-074, E19 segment « Mon QR » (PRD FR-040; UX E19, "Hors ligne", accessibility line on the QR code; ADR-008).
// Need: the segment shows MY link as a QR code, my name and my @pseudo, « Partager mon lien » (iOS share sheet: the
// text must read well in an Instagram or TikTok story, a DM, Messages: a sentence and the link) and « Réinitialiser
// mon lien » (asks first; the old link and QR code stop working; refused offline, nothing changes). The link holds a
// random code, never the pseudo, the e-mail or the number. « Mon QR » still shows offline. The QR image encodes
// exactly the link: `qrPayload` is that string (the Core Image drawing is UI and not tested here).
// Without a session or a profile there is no link to show.
// Assumed API (EFDomain):
//   SocialPrompt.Kind gains `.resetLink`; `public static func resetLink() -> SocialPrompt`
//     title « Réinitialiser ton lien ? », message says the old link and QR code stop working.
// Assumed API (EFData):
//   @MainActor @Observable public final class MyLinkModel {
//     public enum Screen: Equatable { case loading, ready, signedOut, noProfile, failed }
//     public init(service: any SocialService, isDemo: Bool)
//     public private(set) var screen: Screen
//     public private(set) var link: FriendLink?            // `.ready` only
//     public var qrPayload: String?                        // link.url.absoluteString, nothing else
//     public var displayName: String?, pseudoText: String? // « Léa », « @lea.demo »
//     public var shareText: String?                        // a sentence naming the app, with the link inside
//     public private(set) var message: String?             // offline refusal: « Pas de réseau. Réessaie plus tard. »
//     public private(set) var pendingPrompt: SocialPrompt?
//     public func load() async                            // offline after a good load: keeps the last link, `.ready`
//     public func askReset()                              // pendingPrompt = .resetLink(); changes nothing else
//     public func confirmReset() async                    // new code (service.resetFriendCode()); prompt closed
//     public func cancelPrompt()
//   }

@MainActor
@Suite struct MyLinkModelTests {
    private func model(_ device: Device, isDemo: Bool = true) -> (MyLinkModel, OfflineSwitch) {
        let (service, network) = switchable(device)
        return (MyLinkModel(service: service, isDemo: isDemo), network)
    }

    @Test func itLoadsMyLinkFromMyProfile() async throws {
        let (device, me) = try await deviceWithProfile()
        let (model, _) = model(device)
        #expect(model.screen == .loading)

        await model.load()

        #expect(model.screen == .ready)
        #expect(model.link == FriendLink(code: me.friendCode))
        #expect(model.displayName == "Léa")
        #expect(model.pseudoText == "@\(myPseudo)")
    }

    @Test func theQRCodeEncodesExactlyTheLink() async throws {
        let (device, me) = try await deviceWithProfile()
        let (model, _) = model(device)

        await model.load()

        #expect(model.qrPayload == "espritfestivalier://ami/\(me.friendCode)")
        let payload = try #require(model.qrPayload)
        #expect(FriendLink(url: try #require(URL(string: payload))) == model.link)
    }

    @Test func theLinkHoldsNeitherMyPseudoNorMyEmailNorMyNumber() async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, _) = model(device)

        await model.load()

        let payload = try #require(model.qrPayload).lowercased()
        #expect(!payload.contains(myPseudo))
        #expect(!payload.contains("lea@example.org"))
        #expect(!payload.contains("léa"))
        #expect(!payload.contains("+33"))
    }

    @Test func theShareTextReadsAsASentenceAndCarriesTheLinkOnce() async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, _) = model(device)
        await model.load()
        let payload = try #require(model.qrPayload)

        let text = try #require(model.shareText)

        #expect(text.components(separatedBy: payload).count == 2, "the link appears exactly once")
        #expect(text.contains("Esprit Festivalier"), "says what the link is for")
        #expect(text.count > payload.count + 10, "a sentence around the link, not the bare link")
        #expect(text.count <= 200, "short enough for a story or a DM")
        #expect(!text.lowercased().contains("lea@example.org"))
    }

    @Test func myLinkAndMyShareTextStayOnScreenOffline() async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, network) = model(device)
        await model.load()
        let before = model.link
        let shared = model.shareText
        network.isOffline = true

        await model.load()

        #expect(model.screen == .ready, "« Mon QR » s'affiche hors ligne")
        #expect(model.link == before)
        #expect(model.shareText == shared)
    }

    @Test func loadingOfflineForTheFirstTimeFailsAndRecoversWhenTheNetworkIsBack() async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, network) = model(device)
        network.isOffline = true

        await model.load()
        #expect(model.screen == .failed)
        #expect(model.link == nil)
        #expect(model.qrPayload == nil)

        network.isOffline = false
        await model.load()
        #expect(model.screen == .ready)
        #expect(model.link != nil)
    }

    @Test func signedOutThereIsNoLinkToShow() async {
        let (model, _) = model(signedOutDevice())

        await model.load()

        #expect(model.screen == .signedOut)
        #expect(model.link == nil)
        #expect(model.qrPayload == nil)
        #expect(model.shareText == nil)
    }

    @Test func withoutAProfileThereIsNoLinkToShow() async throws {
        let (model, _) = model(try await signedInDevice())

        await model.load()

        #expect(model.screen == .noProfile)
        #expect(model.link == nil)
        #expect(model.qrPayload == nil)
        #expect(model.shareText == nil)
    }

    // MARK: « Réinitialiser mon lien »

    @Test func resetAsksFirstAndChangesNothingBeforeTheAnswer() async throws {
        let (device, me) = try await deviceWithProfile()
        let (model, _) = model(device)
        await model.load()

        model.askReset()

        let prompt = try #require(model.pendingPrompt)
        #expect(prompt.kind == .resetLink)
        #expect(prompt.title.contains("Réinitialiser"))
        #expect(prompt.message.contains("ancien lien"))
        #expect(model.link == FriendLink(code: me.friendCode))
        #expect(try await device.service.me()?.friendCode == me.friendCode)
    }

    @Test func cancellingTheResetKeepsTheLink() async throws {
        let (device, me) = try await deviceWithProfile()
        let (model, _) = model(device)
        await model.load()
        model.askReset()

        model.cancelPrompt()

        #expect(model.pendingPrompt == nil)
        #expect(model.link == FriendLink(code: me.friendCode))
        #expect(try await device.service.me()?.friendCode == me.friendCode)
    }

    @Test func confirmingTheResetGivesANewLinkAndANewQRCode() async throws {
        let (device, me) = try await deviceWithProfile()
        let (model, _) = model(device)
        await model.load()
        let oldPayload = try #require(model.qrPayload)
        let oldShare = try #require(model.shareText)
        model.askReset()

        await model.confirmReset()

        #expect(model.pendingPrompt == nil)
        #expect(model.message == nil)
        let newCode = try #require(try await device.service.me()?.friendCode)
        #expect(newCode != me.friendCode)
        #expect(model.link == FriendLink(code: newCode))
        #expect(model.qrPayload == "espritfestivalier://ami/\(newCode)")
        #expect(model.qrPayload != oldPayload)
        #expect(try #require(model.shareText) != oldShare)
        #expect(!(try #require(model.shareText)).contains(oldPayload), "the old link is no longer offered")
    }

    @Test func theOldLinkStopsWorkingAfterTheReset() async throws {
        let (device, me) = try await deviceWithProfile()
        let (model, _) = model(device)
        await model.load()
        model.askReset()

        await model.confirmReset()

        var error: SocialError?
        do { _ = try await device.service.person(code: me.friendCode) } catch let caught { error = caught as? SocialError }
        #expect(error == .unknownCode)
    }

    @Test func resetIsRefusedOfflineAndTheLinkStaysTheSame() async throws {
        let (device, me) = try await deviceWithProfile()
        let (model, network) = model(device)
        await model.load()
        model.askReset()
        network.isOffline = true

        await model.confirmReset()

        #expect(model.message == offlineMessage)
        #expect(model.link == FriendLink(code: me.friendCode))
        network.isOffline = false
        #expect(try await device.service.me()?.friendCode == me.friendCode, "nothing was queued or changed")
    }

    @Test func aNewResetAfterARefusedOneWorks() async throws {
        let (device, me) = try await deviceWithProfile()
        let (model, network) = model(device)
        await model.load()
        network.isOffline = true
        model.askReset()
        await model.confirmReset()
        network.isOffline = false

        model.askReset()
        await model.confirmReset()

        #expect(model.message == nil)
        #expect(model.link != FriendLink(code: me.friendCode))
    }

    @Test func confirmingWithoutAskingDoesNothing() async throws {
        let (device, me) = try await deviceWithProfile()
        let (model, _) = model(device)
        await model.load()

        await model.confirmReset()

        #expect(try await device.service.me()?.friendCode == me.friendCode)
    }
}
