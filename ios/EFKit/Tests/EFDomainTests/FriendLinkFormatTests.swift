import Foundation
import Testing
import EFDomain

// STORY-074 / FR-040 (ADR-008 §2): my link is `espritfestivalier://ami/<code>`; it is written from a code and read
// back to the same code. A code is what the server makes: letters and digits, nothing else (the demo ones are
// `DEMO0001`, `EF1A2B`), so a link with anything else in it is not one of ours. Parsing of the scheme, host, empty code
// and extra path is in FriendLinkTests.swift.
// Assumed API (EFDomain, next to `FriendLink.init?(url:)`):
//   FriendLink.init?(code: String)        // nil for an empty code or one with a character other than ASCII letters/digits
//   FriendLink.url: URL                    // espritfestivalier://ami/<code>
//   FriendLink.init?(url:) also refuses a code with other characters, a query and a fragment.

private func friendLink(_ text: String) -> FriendLink? { URL(string: text).flatMap { FriendLink(url: $0) } }

@Suite struct FriendLinkFormatTests {
    @Test func aCodeIsWrittenAsTheFriendAddress() throws {
        let link = try #require(FriendLink(code: "DEMO0001"))

        #expect(link.url.absoluteString == "espritfestivalier://ami/DEMO0001")
    }

    @Test(arguments: ["DEMO0001", "EF1A2B", "k7Q2x9", "a", "0123456789abcdefABCDEF"])
    func whatIsWrittenIsReadBackToTheSameLink(_ code: String) throws {
        let link = try #require(FriendLink(code: code))

        let back = try #require(FriendLink(url: link.url))

        #expect(back == link)
        #expect(back.code == code)
    }

    @Test(arguments: ["", " ", "ab cd", "ab/cd", "ab?x=1", "ab#top", "ab%20cd", "léa", "ab\ncd", "../x", "ab.cd"])
    func aCodeThatIsNotLettersAndDigitsMakesNoLink(_ code: String) {
        #expect(FriendLink(code: code) == nil)
    }

    @Test(arguments: [
        "espritfestivalier://ami/ab%20cd",
        "espritfestivalier://ami/ab%2Fcd",
        "espritfestivalier://ami/l%C3%A9a",
        "espritfestivalier://ami/ab.cd",
        "espritfestivalier://ami/ab-cd",
    ])
    func aReadAddressWithAnotherCharacterIsRefused(_ text: String) {
        #expect(friendLink(text) == nil)
    }

    @Test(arguments: ["espritfestivalier://ami/abc123?pseudo=lea", "espritfestivalier://ami/abc123#top"])
    func aQueryOrAFragmentIsRefused(_ text: String) {
        #expect(friendLink(text) == nil)
    }

    @Test func theSchemeIsReadWhateverItsCase() {
        #expect(friendLink("EspritFestivalier://ami/abc123")?.code == "abc123")
    }

    @Test func twoLinksWithTheSameCodeAreEqual() {
        #expect(FriendLink(code: "abc123") == friendLink("espritfestivalier://ami/abc123"))
        #expect(FriendLink(code: "abc123") != FriendLink(code: "abc124"))
    }
}
