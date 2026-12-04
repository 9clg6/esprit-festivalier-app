import Foundation
import Testing
import EFDomain

// STORY-075, E5 block "Qui y va": the friends line, the avatars, the one VoiceOver sentence, the demo mark.
// Need: UX E5 "Bloc Qui y va" ("Ligne des amis : trois avatars au plus, deux noms au plus, puis « et 3 autres
// amis ». Un seul ami : « Léa y va »."; "Données simulées : DemoCaption sous le bloc"; "Sans compteur ... bouton
// seul"), PRD FR-043 ("avatars et noms de deux amis au plus, puis « et 3 autres amis » ; le total"), sprint plan
// STORY-075 ("Un seul élément VoiceOver pour la ligne des amis et le total").
// Assumed API: `GoingBlock` (EFDomain, STORY-071) gains, computed from `participants` (the init is unchanged):
//   public let friendsText: String?         // nil: no friend named; "Lea y va", "Lea et Tom y vont",
//                                           // "Lea, Tom et 1 autre ami y vont", "Lea, Tom et 3 autres amis y vont"
//   public let avatarNames: [String]        // display names of the first three friends, in the given order
//   public let accessibilityLabel: String?  // the ONE VoiceOver element: friendsText + ". " + totalText;
//                                           // either alone when the other is nil; nil when both are
//   public let showsDemoData: Bool          // true when `participants.isDemo` and the block shows a friend or a
//                                           // total: then the screen puts the `DemoCaption` under the block
// The existing total forms ("1 personne y va", "Tu y vas", "1,2 k y vont") stay as GoingBlockTests specifies.
// Open question (UX silent): the same friends line when I go and friends go too (assumed: unchanged).

private let now = socialNow

private func block(
    friends: [String], total: Int?, going: Bool = false, isDemo: Bool = true
) throws -> GoingBlock {
    try #require(
        GoingBlock(
            festival: festival("hellfest", endsIn: 5), isGoing: going,
            participants: Participants(friends: friends.map(profile), total: total, isDemo: isDemo), now: now))
}

@Suite struct GoingBlockFriendsTests {
    // MARK: Friends line

    @Test func oneFriendIsNamedInTheSingular() throws {
        #expect(try block(friends: ["lea"], total: 128).friendsText == "Lea y va")
    }

    @Test func twoFriendsAreBothNamed() throws {
        #expect(try block(friends: ["lea", "tom"], total: 128).friendsText == "Lea et Tom y vont")
    }

    @Test func aThirdFriendBecomesOneOtherFriend() throws {
        #expect(try block(friends: ["lea", "tom", "karim"], total: 128).friendsText == "Lea, Tom et 1 autre ami y vont")
    }

    @Test func moreFriendsBecomeOtherFriendsInThePlural() throws {
        #expect(
            try block(friends: ["lea", "tom", "karim", "ines", "noah"], total: 128).friendsText
                == "Lea, Tom et 3 autres amis y vont")
    }

    @Test func noFriendMeansNoFriendsLine() throws {
        #expect(try block(friends: [], total: 128).friendsText == nil)
    }

    // MARK: Avatars

    @Test func theAvatarsAreTheFirstThreeFriendsInOrder() throws {
        #expect(
            try block(friends: ["lea", "tom", "karim", "ines"], total: 9).avatarNames == ["Lea", "Tom", "Karim"])
    }

    @Test func fewerFriendsGiveFewerAvatars() throws {
        #expect(try block(friends: ["lea"], total: 9).avatarNames == ["Lea"])
        #expect(try block(friends: [], total: 9).avatarNames.isEmpty)
    }

    // MARK: One VoiceOver element

    @Test func voiceOverReadsTheFriendsLineAndTheTotalAsOneSentence() throws {
        #expect(
            try block(friends: ["lea", "tom"], total: 128).accessibilityLabel == "Lea et Tom y vont. 128 y vont")
        #expect(
            try block(friends: ["lea"], total: 1_234).accessibilityLabel == "Lea y va. 1,2 k y vont")
    }

    @Test func voiceOverReadsTheTotalAloneWithoutFriends() throws {
        #expect(try block(friends: [], total: 128).accessibilityLabel == "128 y vont")
        #expect(try block(friends: [], total: 1, going: true).accessibilityLabel == "Tu y vas")
    }

    @Test func voiceOverReadsTheFriendsAloneWhenThereIsNoCounter() throws {
        #expect(try block(friends: ["lea"], total: nil).accessibilityLabel == "Lea y va")
    }

    @Test func voiceOverSaysNothingWhenThereIsNothingToRead() throws {
        #expect(try block(friends: [], total: nil).accessibilityLabel == nil)
        #expect(try block(friends: [], total: 0).accessibilityLabel == nil)
    }

    // MARK: Demo mark

    @Test func demoDataShownMeansTheCaptionIsNeeded() throws {
        #expect(try block(friends: ["lea"], total: 128).showsDemoData)
        #expect(try block(friends: [], total: 128).showsDemoData)
        #expect(try block(friends: ["lea"], total: nil).showsDemoData)
    }

    @Test func realDataNeverGetsTheCaption() throws {
        #expect(try !block(friends: ["lea"], total: 128, isDemo: false).showsDemoData)
    }

    @Test func aBlockWithNothingToShowNeedsNoCaption() throws {
        #expect(try !block(friends: [], total: nil).showsDemoData)
        #expect(try !block(friends: [], total: 0).showsDemoData)
    }

    @Test func noParticipantsReadYetNeedsNoCaption() throws {
        let alone = try #require(
            GoingBlock(festival: festival("hellfest", endsIn: 5), isGoing: true, participants: nil, now: now))
        #expect(!alone.showsDemoData)
        #expect(alone.friendsText == nil)
        #expect(alone.avatarNames.isEmpty)
    }
}
