import Testing
import EFDomain

// STORY-072: the two confirmations and the report reasons the screens show.
// Need: UX E18 (« Retirer Léa de tes amis ? Elle ne sera pas prévenue. »), E20 (« Bloquer Léa ? Vous ne serez
// plus amis et elle ne pourra plus te trouver. Elle ne sera pas prévenue. »; Signaler: 4 motifs), PRD FR-046
// (« Pseudo ou nom déplacé », « Harcèlement », « Usurpation d'identité », « Autre »), FR-039 (retrait sans notification).
// Assumed API (EFDomain):
//   public struct SocialPrompt: Equatable, Sendable {
//     public enum Kind: Sendable { case block, removeFriend }
//     public let kind: Kind; public let title: String; public let message: String
//     public static func block(named name: String) -> SocialPrompt
//     public static func removeFriend(named name: String) -> SocialPrompt
//   }
//   extension ReportReason { public var title: String }
// The UX sentences are written for a woman; the specs only pin what does not depend on gender.

@Suite struct SocialPromptTests {
    @Test func removingAFriendNamesThemAndSaysTheyWillNotBeTold() {
        let prompt = SocialPrompt.removeFriend(named: "Léa")

        #expect(prompt.kind == .removeFriend)
        #expect(prompt.title == "Retirer Léa de tes amis ?")
        #expect(prompt.message.contains("prévenu"))
    }

    @Test func blockingNamesThePersonAndSaysWhatChanges() {
        let prompt = SocialPrompt.block(named: "Léa")

        #expect(prompt.kind == .block)
        #expect(prompt.title == "Bloquer Léa ?")
        #expect(prompt.message.contains("Vous ne serez plus amis"))
        #expect(prompt.message.contains("prévenu"))
    }

    @Test func theFourReportReasonsReadAsInThePRD() {
        let titles = Dictionary(uniqueKeysWithValues: ReportReason.allCases.map { ($0, $0.title) })

        #expect(titles == [
            .name: "Pseudo ou nom déplacé", .harassment: "Harcèlement",
            .impersonation: "Usurpation d'identité", .other: "Autre"
        ])
    }
}
