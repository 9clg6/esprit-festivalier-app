import Foundation
import Testing
import EFDomain

// STORY-067 / ADR-008 §3 "Invariants" 1 to 7 and 9 to 11, as pure functions of `SocialRules`
// (8 lives in SocialModel, 12 and 13 in the service). One test per rule, named after the rule.
// The ADR names `SocialRules` but not its signatures; chosen here, simplest first (the worker follows them):
//
//   struct FriendPair: Hashable, Sendable { init?(_ a: ID, _ b: ID) }   // unordered; nil for a == b
//   enum SocialRules {
//     struct Edge: Hashable, Sendable { init(from: ID, to: ID) }        // a directed request / block
//     enum RequestOutcome: Equatable, Sendable { case created, alreadyPending, becomesFriendship }
//     static func canTarget(_ other: ID, me: ID) -> Bool                                              // rule 1
//     static func friendship(requester: ID, recipient: ID, accepted: Bool) -> FriendPair?             // rule 2
//     static func requestOutcome(from: ID, to: ID, pending: Set<Edge>, declined: Set<Edge>) -> RequestOutcome   // 3, 4
//     static func relation(of other: ID, me: ID, friends: Set<FriendPair>,
//                          pending: Set<Edge>, declined: Set<Edge>) -> Relation                       // rules 1, 4
//     static func participants(going: Set<ID>, friends: Set<ID>, blocked: Set<ID>, me: ID,
//                              otherCount: Int) -> (namedFriends: Set<ID>, total: Int)               // rule 5
//     static func inviteRefusal(from: ID, to: ID, festival: Festival, now: Date, friends: Set<FriendPair>,
//                               going: [ID: Set<Festival.ID>], previous: [Invitation]) -> SocialError?  // rule 6
//     static func invitationsAccepted(whenGoingTo: Festival.ID, me: ID, in: [Invitation]) -> [Invitation.ID]  // 7
//     static func invitationsCancelled(whenNoLongerGoingTo: Festival.ID, me: ID, in: [Invitation]) -> [Invitation.ID]   // 9
//     static func invitationsCancelled(whenRemovingFriend: ID, me: ID, in: [Invitation]) -> [Invitation.ID]             // 9
//     static func blocking(_ other: ID, me: ID, friends: Set<FriendPair>, pending: Set<Edge>, in: [Invitation])
//         -> (endsFriendship: Bool, requestsDropped: Set<Edge>, invitationsDropped: [Invitation.ID])                // 10
//     static func isHidden(_ a: ID, _ b: ID, blocks: Set<Edge>) -> Bool                                 // 10
//     static func pseudoRefusal(_ pseudo: Pseudo, taken: Set<Pseudo>) -> SocialError?                  // 11
//   }
// ID = SocialProfile.ID (String). Refusals of rule 6 are typed: notFriends, notGoing, festivalEnded, alreadyInvited.
// Expected, but left open by the ADR: the invitee already going, and reserved pseudos, must be refused (nil is wrong).

private typealias Edge = SocialRules.Edge

private func pair(_ a: String, _ b: String) -> FriendPair { FriendPair(a, b)! }

// Rule 1
@Suite struct NoSelfTargetRuleTests {
    @Test func youCannotTargetYourself() {
        #expect(SocialRules.canTarget("me", me: "me") == false)
    }

    @Test func youCanTargetSomeoneElse() {
        #expect(SocialRules.canTarget("karim", me: "me") == true)
    }

    @Test func nobodyIsFriendsWithThemself() {
        #expect(FriendPair("me", "me") == nil)
    }

    @Test func youAreNeverInvitingYourself() {
        let refusal = SocialRules.inviteRefusal(
            from: "me", to: "me", festival: festival("hellfest", endsIn: 5), now: socialNow,
            friends: [], going: ["me": ["hellfest"]], previous: [])
        #expect(refusal != nil)
    }

    @Test func yourOwnRelationIsMe() {
        let relation = SocialRules.relation(of: "me", me: "me", friends: [], pending: [], declined: [])
        #expect(relation == .me)
    }
}

// Rule 2
@Suite struct SymmetricFriendshipRuleTests {
    @Test func aFriendshipIsAnUnorderedPair() {
        #expect(pair("a", "b") == pair("b", "a"))
        #expect(pair("a", "b").hashValue == pair("b", "a").hashValue)
    }

    @Test func aFriendshipIsStoredOnlyOnce() {
        let stored: Set<FriendPair> = [pair("a", "b"), pair("b", "a")]
        #expect(stored.count == 1)
    }

    @Test func acceptingARequestMakesTheTwoFriends() {
        #expect(SocialRules.friendship(requester: "a", recipient: "b", accepted: true) == pair("b", "a"))
    }

    @Test func decliningARequestMakesNoFriendship() {
        #expect(SocialRules.friendship(requester: "a", recipient: "b", accepted: false) == nil)
    }

    @Test func aPendingRequestIsNotAFriendship() {
        let relation = SocialRules.relation(
            of: "b", me: "a", friends: [], pending: [Edge(from: "a", to: "b")], declined: [])
        #expect(relation == .requestSent)
    }

    @Test func aFriendIsAFriendFromBothSides() {
        let friends: Set<FriendPair> = [pair("a", "b")]
        #expect(SocialRules.relation(of: "b", me: "a", friends: friends, pending: [], declined: []) == .friend)
        #expect(SocialRules.relation(of: "a", me: "b", friends: friends, pending: [], declined: []) == .friend)
    }
}

// Rule 3
@Suite struct OnePendingRequestPerPairRuleTests {
    @Test func aFirstRequestIsCreated() {
        #expect(SocialRules.requestOutcome(from: "a", to: "b", pending: [], declined: []) == .created)
    }

    @Test func askingAgainWhileOneIsPendingCreatesNothingNew() {
        let outcome = SocialRules.requestOutcome(
            from: "a", to: "b", pending: [Edge(from: "a", to: "b")], declined: [])
        #expect(outcome == .alreadyPending)
    }

    @Test func aCrossedRequestIsAnAcceptance() {
        let outcome = SocialRules.requestOutcome(
            from: "b", to: "a", pending: [Edge(from: "a", to: "b")], declined: [])
        #expect(outcome == .becomesFriendship)
    }

    @Test func aPendingRequestFromSomeoneElseDoesNotCount() {
        let outcome = SocialRules.requestOutcome(
            from: "a", to: "b", pending: [Edge(from: "c", to: "b")], declined: [])
        #expect(outcome == .created)
    }

    @Test func theRecipientSeesARequestReceived() {
        let relation = SocialRules.relation(
            of: "a", me: "b", friends: [], pending: [Edge(from: "a", to: "b")], declined: [])
        #expect(relation == .requestReceived)
    }
}

// Rule 4
@Suite struct SilentRefusalRuleTests {
    @Test func theRequesterStillReadsRequestSentAfterARefusal() {
        let relation = SocialRules.relation(
            of: "b", me: "a", friends: [], pending: [], declined: [Edge(from: "a", to: "b")])
        #expect(relation == .requestSent)
    }

    @Test func theRequesterCannotSendTheRequestAgain() {
        let outcome = SocialRules.requestOutcome(
            from: "a", to: "b", pending: [], declined: [Edge(from: "a", to: "b")])
        #expect(outcome == .alreadyPending)
    }

    @Test func whoRefusedSeesNoRequestAnymore() {
        let relation = SocialRules.relation(
            of: "a", me: "b", friends: [], pending: [], declined: [Edge(from: "a", to: "b")])
        #expect(relation == .none)
    }

    @Test func whoRefusedMayAskLaterAndItIsARequestNotAFriendship() {
        let outcome = SocialRules.requestOutcome(
            from: "b", to: "a", pending: [], declined: [Edge(from: "a", to: "b")])
        #expect(outcome == .created)
    }
}

// Rule 5
@Suite struct NamesAreForFriendsRuleTests {
    @Test func onlyFriendsAreNamed() {
        let result = SocialRules.participants(
            going: ["me", "karim", "stranger"], friends: ["karim", "lea"], blocked: [], me: "me", otherCount: 0)
        #expect(result.namedFriends == ["karim"])
    }

    @Test func theTotalCountsEveryoneIncludingMe() {
        let result = SocialRules.participants(
            going: ["me", "karim", "stranger"], friends: ["karim"], blocked: [], me: "me", otherCount: 0)
        #expect(result.total == 3)
    }

    @Test func theTotalAddsThePeopleTheAppDoesNotKnow() {
        let result = SocialRules.participants(
            going: ["me", "karim"], friends: ["karim"], blocked: [], me: "me", otherCount: 125)
        #expect(result.total == 127)
    }

    @Test func iAmNeverNamedAmongMyFriends() {
        let result = SocialRules.participants(
            going: ["me"], friends: [], blocked: [], me: "me", otherCount: 0)
        #expect(result.namedFriends.isEmpty)
        #expect(result.total == 1)
    }

    @Test func theTotalIsNeverBelowTheNamedFriendsPlusMe() {
        let result = SocialRules.participants(
            going: ["me", "a", "b"], friends: ["a", "b"], blocked: [], me: "me", otherCount: 0)
        #expect(result.total >= result.namedFriends.count + 1)
    }

    @Test func nobodyGoingMeansNothingNamedAndNoTotal() {
        let result = SocialRules.participants(
            going: [], friends: ["karim"], blocked: [], me: "me", otherCount: 0)
        #expect(result.namedFriends.isEmpty)
        #expect(result.total == 0)
    }
}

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
        #expect(refusal(going: ["me": ["hellfest"], "karim": ["hellfest"]]) != nil)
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

// Rule 10
@Suite struct BlockingRuleTests {
    @Test func blockingEndsTheFriendship() {
        let effect = SocialRules.blocking("karim", me: "me", friends: [pair("me", "karim")], pending: [], in: [])
        #expect(effect.endsFriendship)
    }

    @Test func blockingAStrangerEndsNoFriendship() {
        let effect = SocialRules.blocking("stranger", me: "me", friends: [pair("me", "karim")], pending: [], in: [])
        #expect(!effect.endsFriendship)
    }

    @Test func blockingDropsTheRequestsInBothDirections() {
        let pending: Set<Edge> = [
            Edge(from: "me", to: "karim"), Edge(from: "karim", to: "me"), Edge(from: "lea", to: "me"),
        ]
        let effect = SocialRules.blocking("karim", me: "me", friends: [], pending: pending, in: [])
        #expect(effect.requestsDropped == [Edge(from: "me", to: "karim"), Edge(from: "karim", to: "me")])
    }

    @Test func blockingDropsThePendingInvitationsBetweenTheTwoOnly() {
        let invitations = [
            invitation("i1", from: "me", to: "karim"),
            invitation("i2", from: "karim", to: "me", festival: "rock-en-seine"),
            invitation("i3", from: "me", to: "lea"),
        ]
        let effect = SocialRules.blocking("karim", me: "me", friends: [], pending: [], in: invitations)
        #expect(Set(effect.invitationsDropped) == ["i1", "i2"])
    }

    @Test func aBlockIsNotedOnOneSideButHidesBothWays() {
        let blocks: Set<Edge> = [Edge(from: "me", to: "karim")]
        #expect(SocialRules.isHidden("me", "karim", blocks: blocks))
        #expect(SocialRules.isHidden("karim", "me", blocks: blocks))
    }

    @Test func aBlockDoesNotHideOtherPeople() {
        let blocks: Set<Edge> = [Edge(from: "me", to: "karim")]
        #expect(!SocialRules.isHidden("me", "lea", blocks: blocks))
        #expect(!SocialRules.isHidden("lea", "karim", blocks: blocks))
    }

    @Test func aBlockedPersonIsNeverNamedButStaysInTheTotal() {
        let result = SocialRules.participants(
            going: ["me", "karim", "lea"], friends: ["karim", "lea"], blocked: ["karim"], me: "me", otherCount: 0)
        #expect(result.namedFriends == ["lea"])
        #expect(result.total == 3)
    }
}

// Rule 11
@Suite struct UniquePseudoRuleTests {
    @Test func aFreePseudoIsAccepted() {
        #expect(SocialRules.pseudoRefusal(Pseudo("karim")!, taken: [Pseudo("lea")!]) == nil)
    }

    @Test func aTakenPseudoIsRefused() {
        #expect(SocialRules.pseudoRefusal(Pseudo("karim")!, taken: [Pseudo("karim")!]) == .pseudoTaken)
    }

    @Test func casedDifferentlyItIsStillTaken() {
        #expect(SocialRules.pseudoRefusal(Pseudo("KARIM")!, taken: [Pseudo("karim")!]) == .pseudoTaken)
    }

    @Test(arguments: ["admin", "espritfestivalier", "moderation", "support", "Admin"])
    func aReservedPseudoIsRefused(_ text: String) {
        #expect(SocialRules.pseudoRefusal(Pseudo(text)!, taken: []) != nil)
    }
}
