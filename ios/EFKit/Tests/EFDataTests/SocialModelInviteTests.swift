import Foundation
import Testing
import EFDomain
import EFData

// STORY-076, where « Inviter » shows (UX E5, E17, E20; PRD FR-044; ADR-008 rule 6).
// Need: « Inviter » on E5 and E17 only if I go (and have a profile; UX E5 « ne paraît que si j'y vais et que j'ai un
// profil »; a festival that is over has no E5 block and no invitation); « Inviter à un festival » on E20 for a friend
// lists my upcoming festivals where I go and the friend does not (and I did not invite her to yet), soonest first;
// no such festival -> nothing to offer.
// Assumed API (EFData):
//   on SocialModel (`load()` also learns whether I have a profile; false without an account or a profile):
//     public func canInvite(to festival: Festival) -> Bool     // I go, I have a profile, the festival is not over at `now`
//     public func festivalsToInvite(_ friend: SocialProfile.ID, among festivals: [Festival]) async -> [Festival]
//       // E20: of `festivals`, those I go to, not over at `now`, the friend does not go to, with no invitation of mine
//       // to her yet; by start date. [] when she is not my friend or the service fails.
//   on ParticipantsModel (E17):
//     public var canInvite: Bool                               // I go and have a profile: the screen is .list or .noFriends

@MainActor
private final class NoFavorites: FavoriteSetting {
    func contains(_ id: Festival.ID) -> Bool { false }
    func setFavorite(_ id: Festival.ID, _ isFavorite: Bool) async {}
}

private let today = try! Date("2026-12-04T12:00:00+01:00", strategy: .iso8601)
private let afterTransMusicales = try! Date("2026-12-07T12:00:00+01:00", strategy: .iso8601)

private func catalog() async throws -> [Festival] { try await MockFestivalSource().festivals(updatedSince: nil) }

private func festival(_ id: String) async throws -> Festival {
    try #require(try await catalog().first { $0.id == id })
}

@MainActor
private func model(_ device: Device, now: Date = today) -> SocialModel {
    SocialModel(service: device.service, favorites: NoFavorites(), now: { now })
}

@MainActor
@Suite struct SocialModelCanInviteTests {
    @Test func iCanInviteToAFestivalIGoTo() async throws {
        let (device, _) = try await deviceWithProfile()
        let social = model(device)
        await social.load()

        await social.setGoing(true, festival: "hellfest")

        #expect(social.canInvite(to: try await festival("hellfest")))
    }

    @Test func iCannotInviteToAFestivalIDoNotGoTo() async throws {
        let (device, _) = try await deviceWithProfile()
        let social = model(device)
        await social.load()

        #expect(!social.canInvite(to: try await festival("hellfest")))
    }

    @Test func iCannotInviteWithoutAProfile() async throws {
        let social = model(try await signedInDevice())
        await social.load()

        await social.setGoing(true, festival: "hellfest")

        #expect(!social.canInvite(to: try await festival("hellfest")))
    }

    @Test func iCannotInviteWithoutAnAccount() async throws {
        let social = model(signedOutDevice())
        await social.load()

        await social.setGoing(true, festival: "hellfest")

        #expect(!social.canInvite(to: try await festival("hellfest")))
    }

    @Test func iCannotInviteToAFestivalThatIsOver() async throws {
        let (device, _) = try await deviceWithProfile()
        let social = model(device, now: afterTransMusicales)
        await social.load()
        await social.setGoing(true, festival: "trans-musicales")

        #expect(!social.canInvite(to: try await festival("trans-musicales")))
    }
}

@MainActor
@Suite struct SocialModelFestivalsToInviteTests {
    private func goingToTwo() async throws -> (Device, SocialModel) {
        let (device, _) = try await deviceWithProfile()
        let social = model(device)
        await social.load()
        await social.setGoing(true, festival: "hellfest")
        await social.setGoing(true, festival: "trans-musicales")
        return (device, social)
    }

    @Test func aFriendIsOfferedTheFestivalsIGoToAndSheDoesNot() async throws {
        let (_, social) = try await goingToTwo()

        // Léa goes to hellfest: only trans-musicales is left to offer her.
        let offered = await social.festivalsToInvite("demo-user-01", among: try await catalog())

        #expect(offered.map(\.id) == ["trans-musicales"])
    }

    @Test func festivalsAreOfferedSoonestFirst() async throws {
        let (_, social) = try await goingToTwo()

        // Noah goes to neither: trans-musicales (2026) comes before hellfest (2027).
        let offered = await social.festivalsToInvite("demo-user-04", among: try await catalog())

        #expect(offered.map(\.id) == ["trans-musicales", "hellfest"])
    }

    @Test func aFestivalIDoNotGoToIsNotOffered() async throws {
        let (_, social) = try await goingToTwo()

        let offered = await social.festivalsToInvite("demo-user-04", among: try await catalog())

        #expect(!offered.map(\.id).contains("francofolies"))
    }

    @Test func aFestivalIAlreadyInvitedHerToIsNotOffered() async throws {
        let (device, social) = try await goingToTwo()
        try await device.service.invite(["demo-user-04"], to: "trans-musicales")

        let offered = await social.festivalsToInvite("demo-user-04", among: try await catalog())

        #expect(offered.map(\.id) == ["hellfest"])
    }

    @Test func aFestivalThatIsOverIsNotOffered() async throws {
        let (device, _) = try await deviceWithProfile()
        try await device.service.setGoing(true, festival: "trans-musicales")
        let later = model(device, now: afterTransMusicales)
        await later.load()

        let offered = await later.festivalsToInvite("demo-user-04", among: try await catalog())

        #expect(offered.isEmpty)
    }

    @Test func nothingIsOfferedWhenIGoNowhere() async throws {
        let (device, _) = try await deviceWithProfile()
        let social = model(device)
        await social.load()

        #expect(await social.festivalsToInvite("demo-user-04", among: try await catalog()).isEmpty)
    }

    @Test func nothingIsOfferedToSomeoneWhoIsNotMyFriend() async throws {
        let (_, social) = try await goingToTwo()

        #expect(await social.festivalsToInvite("demo-user-03", among: try await catalog()).isEmpty)
    }
}

@MainActor
@Suite struct ParticipantsModelInviteTests {
    private func participants(_ device: Device, festival: String) async -> ParticipantsModel {
        let model = ParticipantsModel(service: device.service, festival: festival, isDemo: true)
        await model.load()
        return model
    }

    @Test func e17OffersInviteWhenIGo() async throws {
        let (device, _) = try await deviceWithProfile()
        try await device.service.setGoing(true, festival: "vieilles-charrues")

        #expect(await participants(device, festival: "vieilles-charrues").canInvite)
    }

    @Test func e17OffersInviteEvenWhenNoFriendGoesYet() async throws {
        let (device, _) = try await deviceWithProfile()
        try await device.service.setGoing(true, festival: "trans-musicales")

        let model = await participants(device, festival: "trans-musicales")

        #expect(model.screen == .noFriends)
        #expect(model.canInvite)
    }

    @Test func e17OffersNoInviteWhenIDoNotGo() async throws {
        let (device, _) = try await deviceWithProfile()

        #expect(!(await participants(device, festival: "vieilles-charrues").canInvite))
    }

    @Test func e17OffersNoInviteWithoutAProfile() async throws {
        let device = try await signedInDevice()
        try await device.service.setGoing(true, festival: "vieilles-charrues")

        #expect(!(await participants(device, festival: "vieilles-charrues").canInvite))
    }

    @Test func e17OffersNoInviteBeforeItLoads() async throws {
        let (device, _) = try await deviceWithProfile()
        try await device.service.setGoing(true, festival: "vieilles-charrues")

        let model = ParticipantsModel(service: device.service, festival: "vieilles-charrues", isDemo: true)

        #expect(!model.canInvite)
    }
}
