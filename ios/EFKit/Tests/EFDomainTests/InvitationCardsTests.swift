import Foundation
import Testing
import EFDomain

// STORY-076, what E9 (`InvitationCard`, one per festival) and E5 (banner) show, from the invitations I received.
// Need: PRD FR-044 (« Plusieurs amis m'invitent au même festival : une seule carte, "Léa et Karim t'invitent" »;
// « L'invitation disparaît ... à la fin du festival »; a pending invitation only: an accepted or declined one is
// answered), UX E9 « les invitations reçues sont en haut ... elles s'affichent même sans favori », « une par festival ».
// FR-044 for ended festivals was deferred by STORY-070 (`MockSocialService.invitations()` does not filter), so the
// rule is specified here, with the clock passed in. A festival ends at its `endDate`: ending exactly now is not over
// (same as SocialRules rule 6).
// Assumed API (EFDomain):
//   public struct InvitationCardContent: Sendable, Equatable, Identifiable {
//     public let festival: Festival
//     public let inviters: [SocialProfile]          // who invites, earliest invitation first, once each
//     public let invitationIDs: [Invitation.ID]     // every pending invitation the card stands for
//     public var id: Festival.ID { festival.id }
//   }
//   public enum InvitationCards {
//     /// Pending invitations only, one card per festival of `festivals` not over at `now`; cards by festival start,
//     /// then name. An invitation to a festival missing from `festivals` is dropped (nothing to show).
//     public static func cards(from received: [Invitation], festivals: [Festival], now: Date) -> [InvitationCardContent]
//   }

@Suite struct InvitationCardsTests {
    private let hellfest = festival("hellfest", endsIn: 10)
    private let francofolies = festival("francofolies", endsIn: 3)

    private func cards(_ invitations: [Invitation], festivals: [Festival]? = nil) -> [InvitationCardContent] {
        InvitationCards.cards(from: invitations, festivals: festivals ?? [hellfest, francofolies], now: socialNow)
    }

    @Test func noInvitationGivesNoCard() {
        #expect(cards([]).isEmpty)
    }

    @Test func oneInvitationGivesOneCardNamingTheInviterAndTheFestival() throws {
        let card = try #require(cards([invitation("i1", from: "lea", to: "me")]).first)

        #expect(card.festival == hellfest)
        #expect(card.inviters == [profile("lea")])
        #expect(card.invitationIDs == ["i1"])
        #expect(card.id == "hellfest")
    }

    @Test func severalFriendsInvitingToTheSameFestivalMakeOneCard() {
        let result = cards([
            invitation("i1", from: "lea", to: "me"),
            invitation("i2", from: "karim", to: "me")
        ])

        #expect(result.count == 1)
        #expect(result.first?.inviters == [profile("lea"), profile("karim")])
        #expect(result.first?.invitationIDs == ["i1", "i2"])
    }

    @Test func theEarliestInvitationNamesFirst() {
        let late = Invitation(
            id: "i1", festivalId: "hellfest", from: profile("lea"), to: profile("me"),
            sentAt: socialNow.addingTimeInterval(60), status: .pending)
        let early = invitation("i2", from: "karim", to: "me")

        #expect(cards([late, early]).first?.inviters == [profile("karim"), profile("lea")])
    }

    @Test func twoFestivalsMakeTwoCardsSoonestFestivalFirst() {
        let result = cards([
            invitation("i1", from: "lea", to: "me", festival: "hellfest"),
            invitation("i2", from: "lea", to: "me", festival: "francofolies")
        ])

        #expect(result.map(\.id) == ["francofolies", "hellfest"])
    }

    @Test func anAnsweredInvitationHasNoCard() {
        #expect(cards([
            invitation("i1", from: "lea", to: "me", status: .accepted),
            invitation("i2", from: "karim", to: "me", status: .declined)
        ]).isEmpty)
    }

    @Test func anAnsweredInvitationDoesNotJoinTheCardOfAPendingOne() {
        let result = cards([
            invitation("i1", from: "lea", to: "me"),
            invitation("i2", from: "karim", to: "me", status: .declined)
        ])

        #expect(result.first?.inviters == [profile("lea")])
        #expect(result.first?.invitationIDs == ["i1"])
    }

    @Test func anInvitationToAFinishedFestivalIsHidden() {
        let over = festival("hellfest", endsIn: -1)

        #expect(cards([invitation("i1", from: "lea", to: "me")], festivals: [over]).isEmpty)
    }

    @Test func aFestivalEndingExactlyNowStillShowsItsCard() {
        let lastMinute = festival("hellfest", endsIn: 0)

        #expect(cards([invitation("i1", from: "lea", to: "me")], festivals: [lastMinute]).count == 1)
    }

    @Test func aFinishedFestivalHidesOnlyItsOwnCard() {
        let over = festival("hellfest", endsIn: -1)

        let result = cards([
            invitation("i1", from: "lea", to: "me", festival: "hellfest"),
            invitation("i2", from: "lea", to: "me", festival: "francofolies")
        ], festivals: [over, francofolies])

        #expect(result.map(\.id) == ["francofolies"])
    }

    @Test func anInvitationToAFestivalOutsideTheCatalogIsDropped() {
        #expect(cards([invitation("i1", from: "lea", to: "me", festival: "unknown")]).isEmpty)
    }
}
