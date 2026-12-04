import Testing
import EFDesign

// STORY-075, E5 `AvatarStack` (UX E5 "trois avatars au plus"; FR-038 initials avatar, no photo).
// Assumed API (EFDesign): `AvatarStack(names: [String])` (View, decorative for VoiceOver: the friends line next to
// it is the one element), with the pure helper below, `nonisolated` like `PersonRow.initials` (members of a View
// are main-actor isolated in Swift 6.1 and these tests are not):
//   public nonisolated static func visibleNames(_ names: [String]) -> [String]   // the first three, in order

@Suite struct AvatarStackTests {
    @Test func atMostThreeAvatarsAreShownInOrder() {
        #expect(AvatarStack.visibleNames(["Léa", "Tom", "Karim", "Inès"]) == ["Léa", "Tom", "Karim"])
    }

    @Test func fewerNamesAreAllShown() {
        #expect(AvatarStack.visibleNames(["Léa", "Tom"]) == ["Léa", "Tom"])
        #expect(AvatarStack.visibleNames([]).isEmpty)
    }
}
