import Testing
import EFDesign

// STORY-071, `GoingButton` (UX component table): inactive "J'y vais !", active "✓ J'y vais".
// FR-037 VoiceOver: button "J'y vais", with the trait "Sélectionné" when it is on (the trait itself is
// SwiftUI; here the text the screen shows and the label VoiceOver reads, which must not change with the state).
// Assumed API (EFDesign): `GoingButton` (View) with two static, pure helpers
//   public static func title(isGoing: Bool) -> String
//   public static let accessibilityLabel: String

@Suite struct GoingButtonTests {
    @Test func theInactiveButtonInvitesToGo() {
        #expect(GoingButton.title(isGoing: false) == "J'y vais !")
    }

    @Test func theActiveButtonConfirmsWithATick() {
        #expect(GoingButton.title(isGoing: true) == "✓ J'y vais")
    }

    @Test func voiceOverReadsTheSameNameInBothStates() {
        #expect(GoingButton.accessibilityLabel == "J'y vais")
    }
}
