import Foundation
import Testing
import EFDomain

// Invitation rules 6, 7 and 9 (signatures: see SocialRulesTests.swift).

// Rule 6
@Suite struct InvitationRuleTests {
    private let hellfest = festival("hellfest", endsIn: 5)
    private let friends: Set<FriendPair> = [pair("me", "karim")]
    private let going: [String: Set<Festival.ID>] = ["me": ["hellfest"], "karim": []]

    private func refusal(
        to invitee: String = "karim", festival: Festival? = nil, friends: Set<FriendPair>? = nil,
        going: [String: Set<Festival.ID>]? = nil, previous: [Invitation] = []
    ) -> SocialError? {
        SocialRules.inviteRefusal(
            from: "me", to: invitee, festival: festival ?? hellfest, now: socialNow,
            friends: friends ?? self.friends, going: going ?? self.going, previous: previous)
    }

    @Test func aFriendWhoDoesNotGoYetCanBeInvitedToAFestivalIGoTo() {
        #expect(refusal() == nil)
    }

    @Test func youOnlyInviteFriends() {
        #expect(refusal(to: "stranger") == .notFriends)
    }

    @Test func youOnlyInviteToAFestivalYouGoTo() {
        #expect(refusal(going: ["me": [], "karim": []]) == .notGoing)
    }

    @Test func youCannotInviteToAFinishedFestival() {
        let over = festival("hellfest", endsIn: -1)
        #expect(refusal(festival: over) == .festivalEnded)
    }

    @Test func aFestivalEndingExactlyNowIsNotFinished() {
        let lastMinute = festival("hellfest", endsIn: 0)
        #expect(refusal(festival: lastMinute) == nil)
    }

    @Test func youDoNotInviteSomeoneWhoAlreadyGoes() {
        #expect(refusal(going: ["me": ["hellfest"], "karim": ["hellfest"]]) == .alreadyGoing)
    }

    @Test func onlyOneInvitationPerInviterInviteeAndFestival() {
        #expect(refusal(previous: [invitation("i1", from: "me", to: "karim")]) == .alreadyInvited)
    }

    @Test func aDeclinedInvitationStillBlocksANewOneForever() {
        let declined = invitation("i1", from: "me", to: "karim", status: .declined)
        #expect(refusal(previous: [declined]) == .alreadyInvited)
    }

    @Test func anAcceptedInvitationThenLeavingStillBlocksANewOne() {
        let accepted = invitation("i1", from: "me", to: "karim", status: .accepted)
        #expect(refusal(previous: [accepted]) == .alreadyInvited)
    }

    @Test func anInvitationForAnotherFestivalOrFromAnotherPersonDoesNotBlock() {
        let others = [
            invitation("i1", from: "me", to: "karim", festival: "rock-en-seine"),
            invitation("i2", from: "lea", to: "karim"),
            invitation("i3", from: "me", to: "lea"),
        ]
        #expect(refusal(previous: others) == nil)
    }
}

// Rule 7
@Suite struct AcceptingAnInvitationIsGoingRuleTests {
    @Test func sayingGoingAcceptsThePendingInvitationsToThatFestival() {
        let invitations = [
            invitation("i1", from: "karim", to: "me"),
            invitation("i2", from: "lea", to: "me"),
        ]
        let accepted = SocialRules.invitationsAccepted(whenGoingTo: "hellfest", me: "me", in: invitations)
        #expect(Set(accepted) == ["i1", "i2"])
    }

    @Test func invitationsToAnotherFestivalStayPending() {
        let invitations = [invitation("i1", from: "karim", to: "me", festival: "rock-en-seine")]
        #expect(SocialRules.invitationsAccepted(whenGoingTo: "hellfest", me: "me", in: invitations).isEmpty)
    }

    @Test func invitationsISentAreNotAcceptedByMyOwnGoing() {
        let invitations = [invitation("i1", from: "me", to: "karim")]
        #expect(SocialRules.invitationsAccepted(whenGoingTo: "hellfest", me: "me", in: invitations).isEmpty)
    }

    @Test func aDeclinedInvitationIsNotRevived() {
        let invitations = [invitation("i1", from: "karim", to: "me", status: .declined)]
        #expect(SocialRules.invitationsAccepted(whenGoingTo: "hellfest", me: "me", in: invitations).isEmpty)
    }

    @Test func anAlreadyAcceptedInvitationIsNotReportedAgain() {
        let invitations = [invitation("i1", from: "karim", to: "me", status: .accepted)]
        #expect(SocialRules.invitationsAccepted(whenGoingTo: "hellfest", me: "me", in: invitations).isEmpty)
    }
}

// Rule 9
@Suite struct LeavingCancelsInvitationsRuleTests {
    @Test func noLongerGoingCancelsMyPendingInvitationsForThatFestival() {
        let invitations = [
            invitation("i1", from: "me", to: "karim"),
            invitation("i2", from: "me", to: "lea"),
        ]
        let cancelled = SocialRules.invitationsCancelled(whenNoLongerGoingTo: "hellfest", me: "me", in: invitations)
        #expect(Set(cancelled) == ["i1", "i2"])
    }

    @Test func otherFestivalsInvitationsReceivedAndAnsweredOnesStay() {
        let invitations = [
            invitation("i1", from: "me", to: "karim", festival: "rock-en-seine"),
            invitation("i2", from: "karim", to: "me"),
            invitation("i3", from: "me", to: "lea", status: .accepted),
            invitation("i4", from: "me", to: "paul", status: .declined),
        ]
        #expect(SocialRules.invitationsCancelled(whenNoLongerGoingTo: "hellfest", me: "me", in: invitations).isEmpty)
    }
}

@Suite struct RemovingAFriendRuleTests {
    @Test func removingAFriendCancelsThePendingInvitationsBetweenTheTwo() {
        let invitations = [
            invitation("i1", from: "me", to: "karim"),
            invitation("i2", from: "karim", to: "me", festival: "rock-en-seine"),
        ]
        let cancelled = SocialRules.invitationsCancelled(whenRemovingFriend: "karim", me: "me", in: invitations)
        #expect(Set(cancelled) == ["i1", "i2"])
    }

    @Test func invitationsWithOthersAndAnsweredOnesStay() {
        let invitations = [
            invitation("i1", from: "me", to: "lea"),
            invitation("i2", from: "lea", to: "karim"),
            invitation("i3", from: "me", to: "karim", status: .accepted),
            invitation("i4", from: "karim", to: "me", status: .declined),
        ]
        #expect(SocialRules.invitationsCancelled(whenRemovingFriend: "karim", me: "me", in: invitations).isEmpty)
    }
}
