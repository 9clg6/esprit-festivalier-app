import Testing
import EFDesign

// STORY-072, `PersonRow` (UX "Composants", "Accessibilité du social"): avatar with initials, name, « @pseudo »,
// and for a friend « · 2 festivals »; ONE VoiceOver element « Léa Martin, arobase lea.rennes, va à 2 festivals ».
// PRD FR-038: no photo, an initials avatar. Same rule as the existing `ArtistAvatar`: the first letters of the
// first two words, upper case.
// Assumed API (EFDesign): `PersonRow` (View) with pure helpers, all `nonisolated` like `GoingButton.title`
// (members of a View are main-actor isolated in Swift 6.1, and these tests are not):
//   public nonisolated static func initials(of name: String) -> String
//   public nonisolated static func subtitle(pseudo: String, festivalCount: Int?) -> String
//   public nonisolated static func accessibilityLabel(name: String, pseudo: String, festivalCount: Int?) -> String

@Suite struct PersonRowTests {
    @Test func initialsAreTheFirstLettersOfTheFirstTwoWords() {
        #expect(PersonRow.initials(of: "Léa Martin") == "LM")
        #expect(PersonRow.initials(of: "Jean Pierre Dupont") == "JP")
    }

    @Test func aSingleWordGivesOneInitialInUpperCase() {
        #expect(PersonRow.initials(of: "léa") == "L")
    }

    @Test func theSubtitleShowsThePseudoWithItsAtSign() {
        #expect(PersonRow.subtitle(pseudo: "lea.rennes", festivalCount: nil) == "@lea.rennes")
    }

    @Test func theSubtitleCountsFestivalsInTheSingularAndThePlural() {
        #expect(PersonRow.subtitle(pseudo: "lea.rennes", festivalCount: 2) == "@lea.rennes · 2 festivals")
        #expect(PersonRow.subtitle(pseudo: "lea.rennes", festivalCount: 1) == "@lea.rennes · 1 festival")
    }

    @Test func aFriendWhoGoesNowhereShowsNoCount() {
        #expect(PersonRow.subtitle(pseudo: "lea.rennes", festivalCount: 0) == "@lea.rennes")
    }

    @Test func voiceOverReadsOneSentence() {
        #expect(
            PersonRow.accessibilityLabel(name: "Léa Martin", pseudo: "lea.rennes", festivalCount: 2)
                == "Léa Martin, arobase lea.rennes, va à 2 festivals")
        #expect(
            PersonRow.accessibilityLabel(name: "Léa Martin", pseudo: "lea.rennes", festivalCount: 1)
                == "Léa Martin, arobase lea.rennes, va à 1 festival")
        #expect(
            PersonRow.accessibilityLabel(name: "Léa Martin", pseudo: "lea.rennes", festivalCount: nil)
                == "Léa Martin, arobase lea.rennes")
    }
}
