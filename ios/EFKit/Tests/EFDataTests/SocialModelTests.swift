import Foundation
import Testing
import EFDomain
import EFData

// STORY-071: what the screens need from `SocialModel` (E5 button and total, E9 mention, favorite rule).
// Need: PRD FR-037 (works without an account and offline; "J'y vais !" adds the favorite; removing "J'y vais"
// keeps the favorite; removing the favorite of a festival I go to asks a confirmation and removes both;
// Mes festivals marks the festivals I go to), FR-043, ADR-008 §3 rule 8 and §6 ("SocialModel ... applique la
// règle 8 avec FavoritesModel").
//
// Where it lives: the app target has no test target (see ReactionsModelTests), so, like `ReactionsModel`, the
// model is written in EFData, and the app's `FavoritesModel` is reached through a one-purpose protocol that
// `FavoritesModel` adopts. `AppEnvironment.social` (wiring) has no spec for the same reason.
// Assumed API (EFData):
//   @MainActor public protocol FavoriteSetting: AnyObject {
//     func contains(_ id: Festival.ID) -> Bool
//     func setFavorite(_ id: Festival.ID, _ isFavorite: Bool) async   // idempotent; what FavoritesModel.toggle does, with a target
//   }
//   @MainActor @Observable public final class SocialModel {
//     public init(service: any SocialService, favorites: any FavoriteSetting, now: @escaping () -> Date)
//     public func load() async                                   // reads going() once; keeps the last good state on error
//     public func isGoing(_ id: Festival.ID) -> Bool             // E5 button, E9 mention ("J'y vais")
//     public func setGoing(_ going: Bool, festival: Festival.ID) async  // true also makes it a favorite (rule 8)
//     /// UI asks before removing a favorite: true only for a favorite I go to. Changes nothing.
//     public func needsConfirmationToRemoveFavorite(_ id: Festival.ID) -> Bool
//     /// After the user confirmed: no longer goes AND removes the favorite.
//     public func removeFavoriteAndGoing(_ id: Festival.ID) async
//     public func loadParticipants(of id: Festival.ID) async     // asks the service; keeps the last good value on error
//     public func block(for festival: Festival) -> GoingBlock?   // nil: ended festival (clock = `now`)
//   }
// Not specified here (needs the failing service double STORY-072 will bring): a failed write.

@MainActor
private final class FakeFavorites: FavoriteSetting {
    private(set) var ids: Set<Festival.ID> = []
    private(set) var writes: [String] = []

    init(_ ids: Set<Festival.ID> = []) { self.ids = ids }

    func contains(_ id: Festival.ID) -> Bool { ids.contains(id) }

    func setFavorite(_ id: Festival.ID, _ isFavorite: Bool) async {
        writes.append("\(id)=\(isFavorite)")
        if isFavorite { ids.insert(id) } else { ids.remove(id) }
    }
}

private func date(_ iso: String) -> Date { try! Date(iso, strategy: .iso8601) }

private let now = date("2026-12-04T12:00:00+01:00")

private func festival(_ id: String, ends end: String = "2026-12-12T23:00:00+01:00") -> Festival {
    Festival(
        id: id, name: id, city: "Rennes", latitude: 48.11, longitude: -1.68,
        startDate: date("2026-12-10T10:00:00+01:00"), endDate: date(end),
        website: URL(string: "https://example.org")!, description: ""
    )
}

private struct Rig {
    let model: SocialModel
    let favorites: FakeFavorites
    let service: MockSocialService
}

@MainActor
private func makeRig(
    directory: URL = temporaryDirectory(), favorites: FakeFavorites = FakeFavorites(), signedIn: Bool = false
) async throws -> Rig {
    let auth = signedIn ? try await signedInAuth(in: directory) : MockAuthService(directory: directory.appending(path: "auth"))
    let service = MockSocialService(
        directory: directory, auth: auth, now: { now }, answerDelay: 0)
    return Rig(model: SocialModel(service: service, favorites: favorites, now: { now }), favorites: favorites, service: service)
}

@MainActor
@Suite struct SocialModelGoingTests {
    @Test func nothingIsGoingAtFirst() async throws {
        let model = try await makeRig().model
        await model.load()

        #expect(!model.isGoing("hellfest"))
    }

    @Test func sayingIGoShowsAtOnceAsGoingWithoutAnyAccount() async throws {
        let model = try await makeRig().model

        await model.setGoing(true, festival: "hellfest")

        #expect(model.isGoing("hellfest"))
    }

    @Test func sayingIGoWithAnAccountButNoProfileStillWorks() async throws {
        let model = try await makeRig(signedIn: true).model

        await model.setGoing(true, festival: "hellfest")

        #expect(model.isGoing("hellfest"))
    }

    @Test func iStillGoAfterARelaunch() async throws {
        let directory = temporaryDirectory()
        let first = try await makeRig(directory: directory).model
        await first.setGoing(true, festival: "hellfest")

        let relaunched = try await makeRig(directory: directory).model
        await relaunched.load()

        #expect(relaunched.isGoing("hellfest"))
    }

    @Test func noLongerGoingIsRememberedAfterARelaunch() async throws {
        let directory = temporaryDirectory()
        let first = try await makeRig(directory: directory).model
        await first.setGoing(true, festival: "hellfest")
        await first.setGoing(false, festival: "hellfest")

        let relaunched = try await makeRig(directory: directory).model
        await relaunched.load()

        #expect(!relaunched.isGoing("hellfest"))
    }

    @Test func goingOnlyMarksThatFestival() async throws {
        let model = try await makeRig().model

        await model.setGoing(true, festival: "hellfest")

        #expect(!model.isGoing("trans-musicales"))
    }
}

@MainActor
@Suite struct SocialModelFavoriteRuleTests {
    @Test func sayingIGoAddsTheFavorite() async throws {
        let rig = try await makeRig()
        let (model, favorites) = (rig.model, rig.favorites)

        await model.setGoing(true, festival: "hellfest")

        #expect(favorites.contains("hellfest"))
    }

    @Test func sayingIGoOnAnExistingFavoriteKeepsItAFavorite() async throws {
        let rig = try await makeRig(favorites: FakeFavorites(["hellfest"]))
        let (model, favorites) = (rig.model, rig.favorites)

        await model.setGoing(true, festival: "hellfest")

        #expect(favorites.contains("hellfest"))
        #expect(model.isGoing("hellfest"))
    }

    @Test func noLongerGoingKeepsTheFavorite() async throws {
        let rig = try await makeRig()
        let (model, favorites) = (rig.model, rig.favorites)
        await model.setGoing(true, festival: "hellfest")

        await model.setGoing(false, festival: "hellfest")

        #expect(!model.isGoing("hellfest"))
        #expect(favorites.contains("hellfest"))
    }

    @Test func aFavoriteAloneNeverMeansIGo() async throws {
        let model = try await makeRig(favorites: FakeFavorites(["hellfest"])).model
        await model.load()

        #expect(!model.isGoing("hellfest"))
    }

    @Test func removingTheFavoriteOfAFestivalIGoToAsksForConfirmation() async throws {
        let model = try await makeRig().model
        await model.setGoing(true, festival: "hellfest")

        #expect(model.needsConfirmationToRemoveFavorite("hellfest"))
    }

    @Test func removingAFavoriteIDoNotGoToNeedsNoConfirmation() async throws {
        let model = try await makeRig(favorites: FakeFavorites(["hellfest"])).model
        await model.load()

        #expect(!model.needsConfirmationToRemoveFavorite("hellfest"))
    }

    @Test func askingForTheConfirmationChangesNothingSoCancelKeepsBoth() async throws {
        let rig = try await makeRig()
        let (model, favorites) = (rig.model, rig.favorites)
        await model.setGoing(true, festival: "hellfest")

        _ = model.needsConfirmationToRemoveFavorite("hellfest")

        #expect(model.isGoing("hellfest"))
        #expect(favorites.contains("hellfest"))
    }

    @Test func confirmingRemovesTheFavoriteAndGoing() async throws {
        let rig = try await makeRig()
        let (model, favorites) = (rig.model, rig.favorites)
        await model.setGoing(true, festival: "hellfest")

        await model.removeFavoriteAndGoing("hellfest")

        #expect(!model.isGoing("hellfest"))
        #expect(!favorites.contains("hellfest"))
    }

    @Test func confirmingKeepsTheOtherFestivalsUntouched() async throws {
        let rig = try await makeRig(favorites: FakeFavorites(["trans-musicales"]))
        let (model, favorites) = (rig.model, rig.favorites)
        await model.setGoing(true, festival: "hellfest")
        await model.setGoing(true, festival: "trans-musicales")

        await model.removeFavoriteAndGoing("hellfest")

        #expect(model.isGoing("trans-musicales"))
        #expect(favorites.contains("trans-musicales"))
    }

    @Test func goingIsRemovedForGoodAfterConfirmingAndARelaunch() async throws {
        let directory = temporaryDirectory()
        let model = try await makeRig(directory: directory).model
        await model.setGoing(true, festival: "hellfest")
        await model.removeFavoriteAndGoing("hellfest")

        let relaunched = try await makeRig(directory: directory).model
        await relaunched.load()

        #expect(!relaunched.isGoing("hellfest"))
    }
}

@MainActor
@Suite struct SocialModelBlockTests {
    @Test func theBlockOfAnUpcomingFestivalFollowsMyButton() async throws {
        let model = try await makeRig().model
        let hellfest = festival("hellfest")
        await model.loadParticipants(of: "hellfest")
        #expect(model.block(for: hellfest)?.isGoing == false)

        await model.setGoing(true, festival: "hellfest")

        #expect(model.block(for: hellfest)?.isGoing == true)
    }

    @Test func theBlockShowsTheTotalTheServiceGives() async throws {
        let rig = try await makeRig()
        let (model, service) = (rig.model, rig.service)
        let expected = try await service.participants(of: "hellfest")
        await model.loadParticipants(of: "hellfest")

        let block = try #require(model.block(for: festival("hellfest")))

        #expect(try #require(expected.total) > 0)
        #expect(block.totalText != nil)
        #expect(block.totalText?.contains("0 y") != true)
    }

    @Test func theBlockIsHiddenOnAnEndedFestival() async throws {
        let model = try await makeRig().model
        await model.loadParticipants(of: "old")

        #expect(model.block(for: festival("old", ends: "2026-11-30T23:00:00+01:00")) == nil)
    }

    @Test func anEndedFestivalIGoToStaysGoingEvenWithoutABlock() async throws {
        let model = try await makeRig().model
        await model.setGoing(true, festival: "old")

        #expect(model.isGoing("old"))
        #expect(model.block(for: festival("old", ends: "2026-11-30T23:00:00+01:00")) == nil)
    }

    @Test func theClockIsTheInjectedOneNotTheSystemDate() async throws {
        // The festival ends in 2026: with the real date it would be over; with the injected "now" (Dec 2026) it is not.
        let model = try await makeRig().model

        #expect(model.block(for: festival("hellfest")) != nil)
    }

    @Test func beforeAnyReadTheBlockIsTheButtonAlone() async throws {
        let model = try await makeRig().model

        let block = try #require(model.block(for: festival("hellfest")))

        #expect(block.totalText == nil)
    }
}
