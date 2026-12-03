import Foundation
import Testing
import EFDomain

// STORY-067 / FR-040 (ADR-008 §2): `espritfestivalier://ami/<code>`; everything else is refused
// (the https address comes later, ADR-008: "plus tard aussi une adresse https").
// Assumed API (EFDomain): `FriendLink.init?(url: URL)`, `FriendLink.code: String` (kept as written).

private func friendLink(_ text: String) -> FriendLink? { FriendLink(url: URL(string: text)!) }

@Suite struct FriendLinkTests {
    @Test func theFriendSchemeGivesItsCode() {
        #expect(friendLink("espritfestivalier://ami/k7Q2x9")?.code == "k7Q2x9")
    }

    @Test func theCodeKeepsItsCase() {
        #expect(friendLink("espritfestivalier://ami/AbCd")?.code == "AbCd")
    }

    @Test(arguments: [
        "https://ami/abc123",
        "https://esprit-festivalier.fr/ami/abc123",
        "http://ami/abc123",
        "otherapp://ami/abc123",
    ])
    func anotherSchemeIsRefused(_ text: String) {
        #expect(friendLink(text) == nil)
    }

    @Test(arguments: [
        "espritfestivalier://festival/abc123",
        "espritfestivalier://amis/abc123",
        "espritfestivalier://abc123",
    ])
    func anotherHostIsRefused(_ text: String) {
        #expect(friendLink(text) == nil)
    }

    @Test(arguments: ["espritfestivalier://ami", "espritfestivalier://ami/", "espritfestivalier://ami//"])
    func anEmptyCodeIsRefused(_ text: String) {
        #expect(friendLink(text) == nil)
    }

    @Test(arguments: ["espritfestivalier://ami/abc123/extra", "espritfestivalier://ami/abc123/festival/42"])
    func anExtraPathIsRefused(_ text: String) {
        #expect(friendLink(text) == nil)
    }
}
