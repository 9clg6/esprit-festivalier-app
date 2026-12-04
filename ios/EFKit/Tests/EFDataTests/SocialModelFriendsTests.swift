import Foundation
import Testing
import EFDomain
import EFData

// STORY-075 on `SocialModel` (STORY-071): E5 friends line from the loaded participants, E9 mention.
// Need: UX E5 (avatars, names of two friends, total), E9 « J'y vais · 2 amis y vont », ADR-008 rule 5 (only
// friends are named). Demo scenario: friends Léa, Tom, Noah; Léa and Tom go to vieilles-charrues, Léa alone to
// hellfest, nobody to trans-musicales (social-demo.json).
// Assumed API (EFData), added to `SocialModel`; `block(for:)` is unchanged and now carries the friends:
//   public func goingMention(for id: Festival.ID) -> String?
//     // GoingMention.text(isGoing: isGoing(id), friendCount: friends named by the last loaded participants of id);
//     // nil when I do not go; "J'y vais" while the participants are not loaded
// Participants load with `loadParticipants(of:)`, and `setGoing` already reloads them.

@MainActor
private final class NoFavorites: FavoriteSetting {
    func contains(_ id: Festival.ID) -> Bool { false }
    func setFavorite(_ id: Festival.ID, _ isFavorite: Bool) async {}
}

private let now = try! Date("2026-12-04T12:00:00+01:00", strategy: .iso8601)

private func festival(_ id: String) -> Festival {
    Festival(
        id: id, name: id, city: "Rennes", latitude: 48.11, longitude: -1.68,
        startDate: now.addingTimeInterval(86_400), endDate: now.addingTimeInterval(3 * 86_400),
        website: URL(string: "https://example.org")!, description: "")
}

@MainActor
private func modelWithProfile() async throws -> SocialModel {
    let device = try await deviceWithProfile().device
    return SocialModel(service: device.service, favorites: NoFavorites(), now: { now })
}

@MainActor
@Suite struct SocialModelFriendsTests {
    @Test func theBlockNamesTheFriendsWhoGo() async throws {
        let model = try await modelWithProfile()

        await model.loadParticipants(of: "vieilles-charrues")

        let block = try #require(model.block(for: festival("vieilles-charrues")))
        #expect(block.friendsText == "Léa et Tom y vont")
        #expect(block.avatarNames == ["Léa", "Tom"])
        #expect(block.showsDemoData)
    }

    @Test func oneFriendGoingIsWrittenInTheSingular() async throws {
        let model = try await modelWithProfile()

        await model.loadParticipants(of: "hellfest")

        #expect(try #require(model.block(for: festival("hellfest"))).friendsText == "Léa y va")
    }

    @Test func noFriendGoingKeepsTheTotalAndNoFriendsLine() async throws {
        let model = try await modelWithProfile()

        await model.loadParticipants(of: "trans-musicales")

        let block = try #require(model.block(for: festival("trans-musicales")))
        #expect(block.friendsText == nil)
        #expect(block.totalText != nil)
    }

    @Test func withoutAProfileNoFriendIsNamed() async throws {
        let device = try await signedInDevice()
        let model = SocialModel(service: device.service, favorites: NoFavorites(), now: { now })

        await model.loadParticipants(of: "vieilles-charrues")

        #expect(try #require(model.block(for: festival("vieilles-charrues"))).friendsText == nil)
    }

    // MARK: E9

    @Test func aFestivalIGoToMentionsMyFriendsWhoGo() async throws {
        let model = try await modelWithProfile()

        await model.setGoing(true, festival: "vieilles-charrues")
        await model.setGoing(true, festival: "hellfest")

        #expect(model.goingMention(for: "vieilles-charrues") == "J'y vais · 2 amis y vont")
        #expect(model.goingMention(for: "hellfest") == "J'y vais · 1 ami y va")
    }

    @Test func aFestivalIGoToWithoutFriendsMentionsOnlyMe() async throws {
        let model = try await modelWithProfile()

        await model.setGoing(true, festival: "trans-musicales")

        #expect(model.goingMention(for: "trans-musicales") == "J'y vais")
    }

    @Test func beforeTheParticipantsAreKnownTheMentionIsOnlyMine() async throws {
        let model = try await modelWithProfile()
        await model.setGoing(true, festival: "vieilles-charrues")
        let relaunched = try await modelWithProfile()
        await relaunched.setGoing(true, festival: "hellfest")

        // `relaunched` never loaded the participants of vieilles-charrues: nothing to count there.
        #expect(relaunched.goingMention(for: "vieilles-charrues") == nil)
        #expect(model.goingMention(for: "hellfest") == nil)
    }

    @Test func aFestivalIDoNotGoToHasNoMention() async throws {
        let model = try await modelWithProfile()

        await model.loadParticipants(of: "vieilles-charrues")

        #expect(model.goingMention(for: "vieilles-charrues") == nil)
    }
}
