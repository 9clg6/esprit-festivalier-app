import Testing
import EFDomain

// STORY-073, FR-042 « Numéros français par défaut (06… → +33 6…) ; format international accepté », and the contact
// picker / address book, which hand over numbers as people wrote them: `+33 (0)6 12 34 56 78`, `06-12-34-56-78`,
// `(06) 12 34 56 78`, `0033 6 12 34 56 78`, non-breaking spaces.
// Pure function, the existing `PhoneNumber.init?(_:)` (no new API): all of these give the same E.164 value;
// what is not a number still gives nil. The cases of PhoneNumberTests keep passing.

@Suite struct PhoneNumberContactFormatsTests {
    @Test(arguments: [
        "06-12-34-56-78", "(06) 12 34 56 78", "06 12 34 56 78 ", "+33 (0)6 12 34 56 78", "+33 (0) 6 12 34 56 78",
        "0033 6 12 34 56 78", "00 33 6 12 34 56 78", "+33\u{00A0}6\u{00A0}12\u{00A0}34\u{00A0}56\u{00A0}78",
        "+33-6-12-34-56-78", "+33 6.12.34.56.78"
    ])
    func writtenInAnyCommonWayItIsTheSameFrenchNumber(_ text: String) {
        #expect(PhoneNumber(text)?.value == "+33612345678")
    }

    @Test func the00PrefixIsTheInternationalPlus() {
        #expect(PhoneNumber("0044 7911 123456")?.value == "+447911123456")
    }

    @Test(arguments: ["06-12-34-5", "(06) 12 34", "+33 (0)", "00", "06-12-34-56-7a", "tel: abc"])
    func whatIsStillNotANumberIsRefused(_ text: String) {
        #expect(PhoneNumber(text) == nil)
    }
}
