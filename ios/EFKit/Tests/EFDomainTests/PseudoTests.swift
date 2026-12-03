import Foundation
import Testing
import EFDomain

// STORY-067 / FR-038 "Profil social" (ADR-008 §2): a pseudo is 3 to 20 characters of [a-z0-9_.],
// starts with a letter, ends with a letter or a digit; unique without regard to case.
// Decisions specified here (the need leaves them open, see the report):
// - typing capitals is fine and is folded to lower case ("Karim" -> "karim");
// - accents are NOT folded: "Léa" is refused (FR-038: "lettres minuscules sans accent");
// - no trimming: a space anywhere is a forbidden character.
// Assumed API (EFDomain): `Pseudo.init?(_ text: String)`, `Pseudo.value: String` (the folded text).

@Suite struct PseudoTests {
    @Test(arguments: ["abc", "karim", "a.b_c", "kar1m", "abc1", "a23", "x_y.z9"])
    func aWellFormedPseudoIsAccepted(_ text: String) {
        #expect(Pseudo(text)?.value == text)
    }

    @Test func capitalsAreFoldedToLowerCase() {
        #expect(Pseudo("Karim")?.value == "karim")
        #expect(Pseudo("KARIM.B")?.value == "karim.b")
    }

    @Test func twoPseudosThatDifferOnlyByCaseAreTheSamePseudo() {
        #expect(Pseudo("Karim") == Pseudo("kARIM"))
    }

    @Test func threeCharactersIsTheShortestAllowed() {
        #expect(Pseudo("abc") != nil)
        #expect(Pseudo("ab") == nil)
        #expect(Pseudo("a") == nil)
        #expect(Pseudo("") == nil)
    }

    @Test func twentyCharactersIsTheLongestAllowed() {
        #expect(Pseudo(String(repeating: "a", count: 20)) != nil)
        #expect(Pseudo(String(repeating: "a", count: 21)) == nil)
    }

    @Test func theLengthIsCountedAfterFoldingNotInBytes() {
        // 20 ASCII letters in capitals still fit; 20 characters with an accent are refused anyway.
        #expect(Pseudo(String(repeating: "A", count: 20)) != nil)
    }

    @Test(arguments: ["Léa", "élodie", "noël99", "çava", "naïve"])
    func accentsAreRefused(_ text: String) {
        #expect(Pseudo(text) == nil)
    }

    @Test(arguments: ["ka rim", " karim", "karim ", "ka-rim", "ka@rim", "ka/rim", "ka#rim", "karim!", "ka😀rim", "ka\nrim"])
    func forbiddenCharactersAreRefused(_ text: String) {
        #expect(Pseudo(text) == nil)
    }

    @Test(arguments: ["1abc", "9karim", "_abc", ".abc"])
    func aPseudoMustStartWithALetter(_ text: String) {
        #expect(Pseudo(text) == nil)
    }

    @Test(arguments: ["abc_", "abc.", "karim__", "karim.."])
    func aPseudoMustEndWithALetterOrADigit(_ text: String) {
        #expect(Pseudo(text) == nil)
    }
}
