import Foundation
import Testing
import EFDomain

// Rules 10 and 11 (signatures: see SocialRulesTests.swift).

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
