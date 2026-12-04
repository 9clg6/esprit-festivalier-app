import Testing
import EFDesign

// STORY-076, `InvitationCard` (UX « Composants »: avatar, « Léa t'invite », festival, dates, « J'y vais ! »,
// « Pas cette fois »; E9, banner on E5) and PRD FR-044 (« Léa et Karim t'invitent »).
// Assumed API (EFDesign): `InvitationCard` (View, decorative avatar, the card reads as one sentence then two buttons)
// with pure helpers, `nonisolated` (members of a View are main-actor isolated in Swift 6.1, these tests are not):
//   public nonisolated static func title(names: [String]) -> String
//     // "Léa t'invite"; "Léa et Karim t'invitent"; from three, the same wording as the E5 friends line:
//     // "Léa, Karim et 1 autre ami t'invitent", "Léa, Karim et 2 autres amis t'invitent"
//   public nonisolated static let acceptTitle: String        // "J'y vais !" (the same words as GoingButton when off)
//   public nonisolated static let declineTitle: String       // "Pas cette fois"
//   public nonisolated static func accessibilityLabel(names: [String], festival: String, dates: String) -> String
//     // the title, then the festival and the dates: "Léa t'invite, Hellfest, 17–20 juin 2027"

@Suite struct InvitationCardTests {
    @Test func oneFriendInvites() {
        #expect(InvitationCard.title(names: ["Léa"]) == "Léa t'invite")
    }

    @Test func twoFriendsInviteInThePlural() {
        #expect(InvitationCard.title(names: ["Léa", "Karim"]) == "Léa et Karim t'invitent")
    }

    @Test func threeOrMoreFriendsNameTwoAndCountTheOthers() {
        #expect(InvitationCard.title(names: ["Léa", "Karim", "Mano"]) == "Léa, Karim et 1 autre ami t'invitent")
        #expect(InvitationCard.title(names: ["Léa", "Karim", "Mano", "Sam"]) == "Léa, Karim et 2 autres amis t'invitent")
    }

    @Test func theButtonsSayWhatTheyDo() {
        #expect(InvitationCard.acceptTitle == "J'y vais !")
        #expect(InvitationCard.acceptTitle == GoingButton.title(isGoing: false))
        #expect(InvitationCard.declineTitle == "Pas cette fois")
    }

    @Test func voiceOverReadsWhoInvitesToWhatAndWhen() {
        #expect(
            InvitationCard.accessibilityLabel(names: ["Léa"], festival: "Hellfest", dates: "17–20 juin 2027")
                == "Léa t'invite, Hellfest, 17–20 juin 2027")
    }
}
