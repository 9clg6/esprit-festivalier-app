import Foundation
import Testing
import EFDomain

// STORY-067 / FR-042 (ADR-008 §2): E.164. A French number `06 12 34 56 78` becomes `+33612345678`;
// otherwise `+` and 8 to 15 digits. France and the international format only: no phone library.
// Decisions specified here: spaces and dots are separators; a number without `0` or `+` in front
// ("612345678") is refused (we do not guess the country).
// Assumed API (EFDomain): `PhoneNumber.init?(_ text: String)`, `PhoneNumber.value: String` (the E.164 text).

@Suite struct PhoneNumberTests {
    @Test func aFrenchMobileBecomesInternational() {
        #expect(PhoneNumber("0612345678")?.value == "+33612345678")
        #expect(PhoneNumber("0712345678")?.value == "+33712345678")
    }

    @Test func spacesAndDotsAreIgnored() {
        #expect(PhoneNumber("06 12 34 56 78")?.value == "+33612345678")
        #expect(PhoneNumber("06.12.34.56.78")?.value == "+33612345678")
        #expect(PhoneNumber(" 06 12 34 56 78 ")?.value == "+33612345678")
    }

    @Test func aFrenchLandlineIsAcceptedToo() {
        #expect(PhoneNumber("01 23 45 67 89")?.value == "+33123456789")
    }

    @Test func anInternationalNumberIsKept() {
        #expect(PhoneNumber("+33612345678")?.value == "+33612345678")
        #expect(PhoneNumber("+33 6 12 34 56 78")?.value == "+33612345678")
        #expect(PhoneNumber("+44 7911 123456")?.value == "+447911123456")
    }

    @Test func theSameNumberTypedTwoWaysIsTheSameNumber() {
        #expect(PhoneNumber("06 12 34 56 78") == PhoneNumber("+33 6 12 34 56 78"))
    }

    @Test func eightDigitsIsTheShortestInternationalNumber() {
        #expect(PhoneNumber("+12345678") != nil)
        #expect(PhoneNumber("+1234567") == nil)
    }

    @Test func fifteenDigitsIsTheLongestInternationalNumber() {
        #expect(PhoneNumber("+" + String(repeating: "1", count: 15)) != nil)
        #expect(PhoneNumber("+" + String(repeating: "1", count: 16)) == nil)
    }

    @Test(arguments: ["06 12 34", "0612", "06123456789", "061234567"])
    func aFrenchNumberThatIsNotTenDigitsIsRefused(_ text: String) {
        #expect(PhoneNumber(text) == nil)
    }

    @Test(arguments: ["06 12 AB 56 78", "abcdefghij", "+33 6 12 34 56 7x", "+3361234567a"])
    func lettersAreRefused(_ text: String) {
        #expect(PhoneNumber(text) == nil)
    }

    @Test(arguments: ["", "   ", "+", "+ ", "612345678", "12345678"])
    func emptyOrWithoutTheZeroOrPlusIsRefused(_ text: String) {
        #expect(PhoneNumber(text) == nil)
    }
}
