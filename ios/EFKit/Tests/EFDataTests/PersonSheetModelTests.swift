import Foundation
import Testing
import EFDomain
import EFData

// STORY-072, E20 « Personne » (UX table « Relation → action », PRD FR-039, FR-046, ADR-008 §3 rules 1 and 10).
// Need: by relation, none: « Demander en ami »; request sent: « Demande envoyée » (disabled) + « Annuler la
// demande »; request received: « Accepter » + « Refuser »; friend: festivals to come (friends only, nobody else's
// are shown); me: no action, « C'est ton lien. ». The ⋯ menu offers « Bloquer » and « Signaler » on anybody but me,
// plus « Retirer » on a friend. Block: confirmation first, nothing changes before it, the blocked person is not told.
// Report: a reason among four, then « Merci. L'association regarde sous 24 h. » + « Bloquer aussi »; before the
// server, « Démonstration : ce signalement n'est pas envoyé. »; a report neither blocks nor removes the friend.
// `DemoCaption` on a simulated person only. « Inviter à un festival » is STORY-076, not here.
// Assumed API (EFData):
//   @MainActor @Observable public final class PersonSheetModel {
//     public enum Action: Equatable { case requestFriend, requestSent, cancelRequest, accept, refuse }
//     public enum MenuItem: Equatable { case block, report, removeFriend }
//     public enum ReportStep: Equatable { case idle, choosing, sent }
//     public init(service: any SocialService, person: Person, isDemo: Bool)
//     public private(set) var person: Person                  // its relation follows the actions
//     public var actions: [Action]                            // buttons, in this order; `.requestSent` is the disabled one
//     public var menu: [MenuItem]                             // the ⋯ menu, in this order
//     public var notice: String?                              // "C'est ton lien." for me
//     public private(set) var festivals: [Festival.ID]        // friends only, after `load()`
//     public private(set) var message: String?               // offline refusal
//     public private(set) var pendingPrompt: SocialPrompt?
//     public private(set) var reportStep: ReportStep
//     public private(set) var reportThanks: String?, reportDemoNotice: String?   // in .sent
//     public private(set) var isDismissed: Bool               // sheet closes: refused, blocked
//     public var demoCaption: String?
//     public func load() async
//     public func perform(_ action: Action) async
//     public func choose(_ item: MenuItem)                    // .block, .removeFriend: asks; .report: reportStep = .choosing
//     public func confirmPrompt() async
//     public func cancelPrompt()
//     public func report(_ reason: ReportReason) async
//     public func blockAfterReport() async                    // « Bloquer aussi », no second confirmation
//   }

@MainActor
private func sheet(
    _ device: Device, code: String, isDemo: Bool = true, service: (any SocialService)? = nil
) async throws -> PersonSheetModel {
    let service = service ?? device.service
    return PersonSheetModel(service: service, person: try await service.person(code: code), isDemo: isDemo)
}

@MainActor
private func friendSheet(_ device: Device) async throws -> PersonSheetModel {
    let friend = try #require(try await device.service.friends().first).profile
    let demo = try #require(try demoPeople().first { $0.id == friend.id })
    return try await sheet(device, code: demo.friendCode)
}

@MainActor
@Suite struct PersonSheetRelationTests {
    @Test func aStrangerCanBeAskedAsAFriend() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)

        let model = try await sheet(device, code: other.friendCode)

        #expect(model.person.relation == .none)
        #expect(model.actions == [.requestFriend])
        #expect(model.menu == [.block, .report])
    }

    @Test func askingAsAFriendSendsTheRequestAndTheButtonBecomesRequestSent() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        let model = try await sheet(device, code: other.friendCode)

        await model.perform(.requestFriend)

        #expect(model.actions == [.requestSent, .cancelRequest])
        #expect(try await isRequested(other.id, on: device))
    }

    @Test func aSentRequestCanBeCancelled() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        let model = try await sheet(device, code: other.friendCode)
        await model.perform(.requestFriend)

        await model.perform(.cancelRequest)

        #expect(model.actions == [.requestFriend])
        #expect(!(try await isRequested(other.id, on: device)))
    }

    @Test func aRequestIAlreadySentReadsRequestSentOnOpening() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: false)
        try await device.service.requestFriend(.pseudo(try pseudo(other.pseudo)))

        let model = try await sheet(device, code: other.friendCode)

        #expect(model.actions == [.requestSent, .cancelRequest])
        #expect(model.menu == [.block, .report])
    }

    @Test func aReceivedRequestCanBeAccepted() async throws {
        let (device, _) = try await deviceWithProfile()
        let asker = try #require(try await device.service.requests().received.first).from
        let code = try #require(try demoPeople().first { $0.id == asker.id }).friendCode
        let model = try await sheet(device, code: code)
        #expect(model.actions == [.accept, .refuse])

        await model.perform(.accept)

        #expect(model.person.relation == .friend)
        #expect(try await isFriend(asker.id, on: device))
        #expect(!model.isDismissed)
    }

    @Test func aReceivedRequestCanBeRefusedAndTheSheetCloses() async throws {
        let (device, _) = try await deviceWithProfile()
        let asker = try #require(try await device.service.requests().received.first).from
        let code = try #require(try demoPeople().first { $0.id == asker.id }).friendCode
        let model = try await sheet(device, code: code)

        await model.perform(.refuse)

        #expect(model.isDismissed)
        #expect(!(try await isFriend(asker.id, on: device)))
        #expect(try await device.service.requests().received.isEmpty)
    }

    @Test func aFriendHasNoRequestButtonAndCanBeRemoved() async throws {
        let (device, _) = try await deviceWithProfile()

        let model = try await friendSheet(device)

        #expect(model.person.relation == .friend)
        #expect(model.actions.isEmpty)
        #expect(model.menu == [.removeFriend, .block, .report])
    }

    @Test func aFriendShowsTheFestivalsTheyGoTo() async throws {
        let (device, _) = try await deviceWithProfile()
        let model = try await friendSheet(device)
        let expected = try #require(try demoPeople().first { $0.id == model.person.profile.id }).festivals

        await model.load()

        #expect(model.festivals == expected)
        #expect(!model.festivals.isEmpty)
    }

    @Test func aNonFriendNeverShowsFestivals() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        let model = try await sheet(device, code: other.friendCode)

        await model.load()

        #expect(model.festivals.isEmpty)
    }

    @Test func myOwnLinkOffersNothingAndSaysSo() async throws {
        let (device, me) = try await deviceWithProfile()

        let model = try await sheet(device, code: me.friendCode)

        #expect(model.person.relation == .me)
        #expect(model.actions.isEmpty)
        #expect(model.menu.isEmpty)
        #expect(model.notice == "C'est ton lien.")
    }

    @Test func otherRelationsHaveNoNotice() async throws {
        let (device, _) = try await deviceWithProfile()

        #expect(try await friendSheet(device).notice == nil)
    }

    // MARK: Demo caption

    @Test func aSimulatedPersonCarriesTheDemoCaptionOnlyWithDemoData() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)

        #expect(try await sheet(device, code: other.friendCode, isDemo: true).demoCaption != nil)
        #expect(try await sheet(device, code: other.friendCode, isDemo: false).demoCaption == nil)
    }

    @Test func myOwnSheetIsNotSimulated() async throws {
        let (device, me) = try await deviceWithProfile()

        #expect(try await sheet(device, code: me.friendCode, isDemo: true).demoCaption == nil)
    }

    // MARK: Offline

    @Test func offlineAskingAFriendSaysSoAndChangesNothing() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        let (service, network) = switchable(device)
        let model = try await sheet(device, code: other.friendCode, service: service)
        network.isOffline = true

        await model.perform(.requestFriend)

        #expect(model.message == offlineMessage)
        #expect(model.actions == [.requestFriend])
        #expect(!(try await isRequested(other.id, on: device)))
    }
}

@MainActor
@Suite struct PersonSheetSafetyTests {
    @Test func blockingAsksFirstAndChangesNothingYet() async throws {
        let (device, _) = try await deviceWithProfile()
        let model = try await friendSheet(device)

        model.choose(.block)

        #expect(model.pendingPrompt == SocialPrompt.block(named: model.person.profile.displayName))
        #expect(try await device.service.blocked().isEmpty)
        #expect(!model.isDismissed)
    }

    @Test func cancellingTheBlockChangesNothing() async throws {
        let (device, _) = try await deviceWithProfile()
        let model = try await friendSheet(device)
        model.choose(.block)

        model.cancelPrompt()
        await model.confirmPrompt()

        #expect(model.pendingPrompt == nil)
        #expect(try await device.service.blocked().isEmpty)
        #expect(try await isFriend(model.person.profile.id, on: device))
    }

    @Test func confirmingTheBlockEndsTheFriendshipHidesThePersonAndClosesTheSheet() async throws {
        let (device, _) = try await deviceWithProfile()
        let model = try await friendSheet(device)
        let id = model.person.profile.id
        let pseudo = model.person.profile.pseudo.value
        model.choose(.block)

        await model.confirmPrompt()

        #expect(try await device.service.blocked().map(\.id) == [id])
        #expect(!(try await isFriend(id, on: device)))
        #expect(try await device.service.search(pseudoPrefix: pseudo).isEmpty)
        #expect(model.isDismissed)
    }

    @Test func aStrangerCanBeBlockedToo() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        let model = try await sheet(device, code: other.friendCode)
        model.choose(.block)

        await model.confirmPrompt()

        #expect(try await device.service.blocked().map(\.id) == [other.id])
    }

    @Test func removingAFriendAsksFirstThenRemovesThem() async throws {
        let (device, _) = try await deviceWithProfile()
        let model = try await friendSheet(device)
        let id = model.person.profile.id
        model.choose(.removeFriend)
        #expect(model.pendingPrompt == SocialPrompt.removeFriend(named: model.person.profile.displayName))
        #expect(try await isFriend(id, on: device))

        await model.confirmPrompt()

        #expect(!(try await isFriend(id, on: device)))
        #expect(try await device.service.blocked().isEmpty)
    }

    @Test func offlineABlockSaysSoAndBlocksNobody() async throws {
        let (device, _) = try await deviceWithProfile()
        let (service, network) = switchable(device)
        let friend = try #require(try await device.service.friends().first).profile
        let code = try #require(try demoPeople().first { $0.id == friend.id }).friendCode
        let model = try await sheet(device, code: code, service: service)
        model.choose(.block)
        network.isOffline = true

        await model.confirmPrompt()

        #expect(model.message == offlineMessage)
        #expect(!model.isDismissed)
        network.isOffline = false
        #expect(try await device.service.blocked().isEmpty)
    }

    // MARK: Report

    @Test func reportingFirstOffersTheReasons() async throws {
        let (device, _) = try await deviceWithProfile()
        let model = try await friendSheet(device)
        #expect(model.reportStep == .idle)

        model.choose(.report)

        #expect(model.reportStep == .choosing)
        #expect(model.reportThanks == nil)
    }

    @Test func reportingKeepsTheReportThanksAndOffersToBlock() async throws {
        let (device, _) = try await deviceWithProfile()
        let model = try await friendSheet(device)
        let id = model.person.profile.id
        model.choose(.report)

        await model.report(.harassment)

        #expect(model.reportStep == .sent)
        #expect(model.reportThanks == "Merci. L'association regarde sous 24 h.")
        let stored = try String(contentsOf: device.directory.appending(path: "social.json"), encoding: .utf8)
        #expect(stored.contains(id) && stored.contains(ReportReason.harassment.rawValue))
    }

    @Test func aReportDoesNotBlockNorRemoveTheFriend() async throws {
        let (device, _) = try await deviceWithProfile()
        let model = try await friendSheet(device)
        model.choose(.report)

        await model.report(.name)

        #expect(try await device.service.blocked().isEmpty)
        #expect(try await isFriend(model.person.profile.id, on: device))
        #expect(!model.isDismissed)
    }

    @Test func beforeTheServerTheReportSaysItStaysOnTheDevice() async throws {
        let (device, _) = try await deviceWithProfile()
        let demo = try await friendSheet(device)
        demo.choose(.report)
        await demo.report(.other)

        #expect(demo.reportDemoNotice == "Démonstration : ce signalement n'est pas envoyé.")
    }

    @Test func withoutDemoDataThereIsNoDemoNotice() async throws {
        let (device, _) = try await deviceWithProfile()
        let friend = try #require(try await device.service.friends().first).profile
        let code = try #require(try demoPeople().first { $0.id == friend.id }).friendCode
        let model = try await sheet(device, code: code, isDemo: false)
        model.choose(.report)

        await model.report(.other)

        #expect(model.reportDemoNotice == nil)
    }

    @Test func blockingAlsoFromTheReportBlocksWithoutAskingAgain() async throws {
        let (device, _) = try await deviceWithProfile()
        let model = try await friendSheet(device)
        let id = model.person.profile.id
        model.choose(.report)
        await model.report(.impersonation)

        await model.blockAfterReport()

        #expect(try await device.service.blocked().map(\.id) == [id])
        #expect(!(try await isFriend(id, on: device)))
        #expect(model.isDismissed)
    }

    @Test func offlineAReportSaysSoAndStaysOnTheReasons() async throws {
        let (device, _) = try await deviceWithProfile()
        let (service, network) = switchable(device)
        let friend = try #require(try await device.service.friends().first).profile
        let code = try #require(try demoPeople().first { $0.id == friend.id }).friendCode
        let model = try await sheet(device, code: code, service: service)
        model.choose(.report)
        network.isOffline = true

        await model.report(.harassment)

        #expect(model.message == offlineMessage)
        #expect(model.reportStep == .choosing)
    }
}
