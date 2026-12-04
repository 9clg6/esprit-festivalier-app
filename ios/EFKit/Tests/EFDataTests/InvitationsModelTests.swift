import Foundation
import Testing
import EFDomain
import EFData

// STORY-076, the invitation cards of E9 and the banner of E5 (UX E9, E5; PRD FR-044, FR-037; ADR-008 rules 7, 8).
// Need: the invitations I received show as one card per festival, even without any favorite; « J'y vais ! » accepts:
// I go, the festival becomes a favorite (rule 8, through `SocialModel` and `FavoriteSetting`), the card goes;
// « Pas cette fois » removes the card, I do not go, nothing becomes a favorite; the invitations of a festival that is
// over are hidden (FR-044; STORY-070 left it open and `MockSocialService.invitations()` does not filter, so it is
// done here, on the injected clock); without an account there is no card and no error; offline keeps the last cards.
// Demo scenario (ADR-008 §5): one invitation from Léa (demo-user-01) to hellfest (2027-06-17 to 2027-06-20).
// Assumed API (EFData):
//   @MainActor @Observable public final class InvitationsModel {
//     public init(service: any SocialService, social: SocialModel, festivals: any FestivalSource, now: @escaping () -> Date)
//     public private(set) var cards: [InvitationCardContent]   // E9, top of the screen; [] until `load()`
//     public private(set) var isOffline: Bool                  // the last known cards are shown, with the banner
//     public private(set) var message: String?                 // last refusal, nil after a success
//     public func load() async                                 // keeps the last good cards on error
//     public func banner(for festival: Festival.ID) -> InvitationCardContent?   // E5: the card of that festival, if any
//     public func accept(_ card: InvitationCardContent) async  // social.setGoing(true, ...) then reload
//     public func decline(_ card: InvitationCardContent) async  // answer(invitation:going: false) for each of its invitations, then reload
//   }

@MainActor
private final class RecordingFavorites: FavoriteSetting {
    private(set) var ids: Set<Festival.ID> = []
    private(set) var writes: [String] = []

    func contains(_ id: Festival.ID) -> Bool { ids.contains(id) }

    func setFavorite(_ id: Festival.ID, _ isFavorite: Bool) async {
        writes.append("\(id)=\(isFavorite)")
        if isFavorite { ids.insert(id) } else { ids.remove(id) }
    }
}

private let today = try! Date("2026-12-04T12:00:00+01:00", strategy: .iso8601)
private let afterHellfest = try! Date("2027-06-21T12:00:00+02:00", strategy: .iso8601)

private struct Rig {
    let model: InvitationsModel
    let social: SocialModel
    let favorites: RecordingFavorites
    let device: Device
}

@MainActor
private func rig(
    device: Device? = nil, service: (any SocialService)? = nil, now: Date = today
) async throws -> Rig {
    let fresh = device == nil ? try await deviceWithProfile().device : nil
    let device = try #require(device ?? fresh)
    let service = service ?? device.service
    let favorites = RecordingFavorites()
    let social = SocialModel(service: service, favorites: favorites, now: { now })
    let model = InvitationsModel(
        service: service, social: social, festivals: MockFestivalSource(), now: { now })
    return Rig(model: model, social: social, favorites: favorites, device: device)
}

@MainActor
@Suite struct InvitationsModelTests {
    @Test func theScenarioInvitationIsOneCardFromLeaToHellfest() async throws {
        let rig = try await rig()

        await rig.model.load()

        let card = try #require(rig.model.cards.first)
        #expect(rig.model.cards.count == 1)
        #expect(card.festival.id == "hellfest")
        #expect(card.inviters.map(\.displayName) == ["Léa"])
    }

    @Test func theCardShowsWithoutAnyFavorite() async throws {
        let rig = try await rig()

        await rig.model.load()

        #expect(!rig.favorites.contains("hellfest"))
        #expect(rig.model.cards.count == 1)
    }

    @Test func thereIsNoCardBeforeTheFirstLoad() async throws {
        #expect(try await rig().model.cards.isEmpty)
    }

    @Test func e5ShowsTheBannerOfTheFestivalThatInvitesMeAndNoOther() async throws {
        let rig = try await rig()
        await rig.model.load()

        #expect(rig.model.banner(for: "hellfest")?.inviters.map(\.displayName) == ["Léa"])
        #expect(rig.model.banner(for: "francofolies") == nil)
    }

    // MARK: « J'y vais ! »

    @Test func acceptingMakesMeGoAndAddsTheFavorite() async throws {
        let rig = try await rig()
        await rig.model.load()
        let card = try #require(rig.model.cards.first)

        await rig.model.accept(card)

        #expect(rig.social.isGoing("hellfest"))
        #expect(rig.favorites.contains("hellfest"))
        #expect(try await rig.device.service.going().contains { $0.festivalId == "hellfest" && !$0.deleted })
    }

    @Test func acceptingRemovesTheCardAndTheBanner() async throws {
        let rig = try await rig()
        await rig.model.load()
        let card = try #require(rig.model.cards.first)

        await rig.model.accept(card)

        #expect(rig.model.cards.isEmpty)
        #expect(rig.model.banner(for: "hellfest") == nil)
        #expect(try await pendingReceived(on: rig.device).isEmpty)
    }

    @Test func acceptingWorksOffline() async throws {
        let device = try await deviceWithProfile().device
        let (service, network) = switchable(device)
        let rig = try await rig(device: device, service: service)
        await rig.model.load()
        let card = try #require(rig.model.cards.first)
        network.isOffline = true

        await rig.model.accept(card)

        #expect(rig.social.isGoing("hellfest"))
        #expect(rig.favorites.contains("hellfest"))
    }

    // MARK: « Pas cette fois »

    @Test func decliningRemovesTheCard() async throws {
        let rig = try await rig()
        await rig.model.load()
        let card = try #require(rig.model.cards.first)

        await rig.model.decline(card)

        #expect(rig.model.cards.isEmpty)
        #expect(rig.model.banner(for: "hellfest") == nil)
    }

    @Test func decliningDoesNotMakeMeGoNorAddsAFavorite() async throws {
        let rig = try await rig()
        await rig.model.load()
        let card = try #require(rig.model.cards.first)

        await rig.model.decline(card)

        #expect(!rig.social.isGoing("hellfest"))
        #expect(rig.favorites.writes.isEmpty)
        #expect(try await rig.device.service.going().filter { !$0.deleted }.isEmpty)
    }

    @Test func aDeclinedCardStaysGoneAfterAReload() async throws {
        let rig = try await rig()
        await rig.model.load()
        let card = try #require(rig.model.cards.first)
        await rig.model.decline(card)

        await rig.model.load()

        #expect(rig.model.cards.isEmpty)
    }

    // MARK: Festival over, no account, offline

    @Test func theInvitationToAFestivalThatIsOverHasNoCard() async throws {
        let rig = try await rig(now: afterHellfest)

        await rig.model.load()

        #expect(rig.model.cards.isEmpty)
        #expect(rig.model.banner(for: "hellfest") == nil)
    }

    @Test func withoutAnAccountThereIsNoCardAndNoOfflineBanner() async throws {
        let rig = try await rig(device: signedOutDevice())

        await rig.model.load()

        #expect(rig.model.cards.isEmpty)
        #expect(!rig.model.isOffline)
    }

    @Test func withoutAProfileThereIsNoCard() async throws {
        let rig = try await rig(device: signedInDevice())

        await rig.model.load()

        #expect(rig.model.cards.isEmpty)
        #expect(!rig.model.isOffline)
    }

    @Test func offlineAtFirstLoadShowsNoCardAndTheOfflineBanner() async throws {
        let device = try await deviceWithProfile().device
        let (service, network) = switchable(device)
        let rig = try await rig(device: device, service: service)
        network.isOffline = true

        await rig.model.load()

        #expect(rig.model.cards.isEmpty)
        #expect(rig.model.isOffline)
    }

    @Test func offlineAfterASuccessKeepsTheLastCardsWithTheBanner() async throws {
        let device = try await deviceWithProfile().device
        let (service, network) = switchable(device)
        let rig = try await rig(device: device, service: service)
        await rig.model.load()
        network.isOffline = true

        await rig.model.load()

        #expect(rig.model.cards.map(\.id) == ["hellfest"])
        #expect(rig.model.isOffline)
    }

    @Test func comingBackOnlineClearsTheBanner() async throws {
        let device = try await deviceWithProfile().device
        let (service, network) = switchable(device)
        let rig = try await rig(device: device, service: service)
        await rig.model.load()
        network.isOffline = true
        await rig.model.load()
        network.isOffline = false

        await rig.model.load()

        #expect(!rig.model.isOffline)
        #expect(rig.model.cards.map(\.id) == ["hellfest"])
    }
}
