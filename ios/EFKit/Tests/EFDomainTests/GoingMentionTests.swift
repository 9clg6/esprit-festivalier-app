import Testing
import EFDomain

// STORY-075, E9 "Mes festivals": « J'y vais · 2 amis y vont » (sprint plan; UX E9, PRD FR-037 "Mes festivals
// marque les festivals où j'y vais"). STORY-071 shows « J'y vais » alone; the friends are added after a « · ».
// Assumed API (EFDomain, pure; a festival that ended still gets its mention, so it is not part of `GoingBlock`):
//   public enum GoingMention {
//     public static func text(isGoing: Bool, friendCount: Int) -> String?
//   }
// Open question (UX silent): friends who go while I do not: assumed no mention (the line starts with « J'y vais »).

@Suite struct GoingMentionTests {
    @Test func iGoWithoutFriendsReadsIGo() {
        #expect(GoingMention.text(isGoing: true, friendCount: 0) == "J'y vais")
    }

    @Test func oneFriendIsInTheSingular() {
        #expect(GoingMention.text(isGoing: true, friendCount: 1) == "J'y vais · 1 ami y va")
    }

    @Test func severalFriendsAreInThePlural() {
        #expect(GoingMention.text(isGoing: true, friendCount: 2) == "J'y vais · 2 amis y vont")
        #expect(GoingMention.text(isGoing: true, friendCount: 12) == "J'y vais · 12 amis y vont")
    }

    @Test func withoutMeThereIsNoMention() {
        #expect(GoingMention.text(isGoing: false, friendCount: 0) == nil)
        #expect(GoingMention.text(isGoing: false, friendCount: 2) == nil)
    }
}
