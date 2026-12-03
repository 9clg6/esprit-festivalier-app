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
