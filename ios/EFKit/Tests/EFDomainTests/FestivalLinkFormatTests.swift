import Foundation
import Testing
import EFDomain

// STORY-085 « Partager un festival » (decision of 2026-12-04): a festival is shared as `espritfestivalier://festival/<id>`,
// written from a festival id and read back to the same id. An id is what the catalog uses: ASCII letters, digits and
// hyphens (`hellfest`, `vieilles-charrues`); anything else is not one of ours. Same rules as `FriendLink`, other host:
// the two links never read each other (`ami` / `festival`).
// Assumed API (EFDomain, next to `FriendLink`):
//   public struct FestivalLink: Sendable, Hashable {
//     public let id: Festival.ID                       // kept as written
//     public init?(id: Festival.ID)                    // nil for an empty id or a character other than ASCII letters/digits/"-"
//     public init?(url: URL)                           // scheme espritfestivalier (any case), host festival, one path segment,
//                                                      // no query, no fragment, same id rule
//     public var url: URL                              // espritfestivalier://festival/<id>
//   }

private func festivalLink(_ text: String) -> FestivalLink? { URL(string: text).flatMap { FestivalLink(url: $0) } }

@Suite struct FestivalLinkFormatTests {
    @Test func anIdIsWrittenAsTheFestivalAddress() throws {
        let link = try #require(FestivalLink(id: "vieilles-charrues"))

        #expect(link.url.absoluteString == "espritfestivalier://festival/vieilles-charrues")
    }

    @Test(arguments: ["hellfest", "vieilles-charrues", "trans-musicales", "a", "festival-2027", "Hellfest", "0123-abcXYZ"])
    func whatIsWrittenIsReadBackToTheSameLink(_ id: String) throws {
        let link = try #require(FestivalLink(id: id))

        let back = try #require(FestivalLink(url: link.url))

        #expect(back == link)
        #expect(back.id == id)
    }

    @Test func theIdKeepsItsCase() {
        #expect(festivalLink("espritfestivalier://festival/AbCd")?.id == "AbCd")
    }

    @Test(arguments: ["", " ", "ab cd", "ab/cd", "ab?x=1", "ab#top", "ab%20cd", "léa", "ab\ncd", "../x", "ab.cd", "ab_cd"])
    func anIdThatIsNotLettersDigitsAndHyphensMakesNoLink(_ id: String) {
        #expect(FestivalLink(id: id) == nil)
    }

    @Test(arguments: [
        "https://festival/hellfest",
        "https://esprit-festivalier.fr/festival/hellfest",
        "http://festival/hellfest",
        "otherapp://festival/hellfest",
    ])
    func anotherSchemeIsRefused(_ text: String) {
        #expect(festivalLink(text) == nil)
    }

    @Test(arguments: [
        "espritfestivalier://ami/hellfest",
        "espritfestivalier://festivals/hellfest",
        "espritfestivalier://hellfest",
    ])
    func anotherHostIsRefused(_ text: String) {
        #expect(festivalLink(text) == nil)
    }

    @Test(arguments: ["espritfestivalier://festival", "espritfestivalier://festival/", "espritfestivalier://festival//"])
    func anEmptyIdIsRefused(_ text: String) {
        #expect(festivalLink(text) == nil)
    }

    @Test(arguments: ["espritfestivalier://festival/hellfest/extra", "espritfestivalier://festival/hellfest/ami/abc123"])
    func anExtraPathIsRefused(_ text: String) {
        #expect(festivalLink(text) == nil)
    }

    @Test(arguments: [
        "espritfestivalier://festival/ab%20cd",
        "espritfestivalier://festival/ab%2Fcd",
        "espritfestivalier://festival/ab.cd",
        "espritfestivalier://festival/l%C3%A9a",
    ])
    func aReadAddressWithAnotherCharacterIsRefused(_ text: String) {
        #expect(festivalLink(text) == nil)
    }

    @Test(arguments: ["espritfestivalier://festival/hellfest?utm_source=x", "espritfestivalier://festival/hellfest#top"])
    func aQueryOrAFragmentIsRefused(_ text: String) {
        #expect(festivalLink(text) == nil)
    }

    @Test func theSchemeIsReadWhateverItsCase() {
        #expect(festivalLink("EspritFestivalier://festival/hellfest")?.id == "hellfest")
    }

    @Test func twoLinksWithTheSameIdAreEqual() {
        #expect(FestivalLink(id: "hellfest") == festivalLink("espritfestivalier://festival/hellfest"))
        #expect(FestivalLink(id: "hellfest") != FestivalLink(id: "eurockeennes"))
    }

    // MARK: no collision with the friend link

    @Test func aFriendLinkIsNotAFestivalLink() throws {
        let friend = try #require(FriendLink(code: "DEMO0001"))

        #expect(FestivalLink(url: friend.url) == nil)
    }

    @Test func aFestivalLinkIsNotAFriendLink() throws {
        let festival = try #require(FestivalLink(id: "hellfest"))

        #expect(FriendLink(url: festival.url) == nil)
    }
}
