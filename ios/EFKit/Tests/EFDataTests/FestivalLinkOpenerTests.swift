import Foundation
import Testing
import EFDomain
import EFData

// STORY-085 « Partager un festival » (decision of 2026-12-04), opening a festival link `espritfestivalier://festival/<id>`
// (festivals are public: no account, no social service, so it works signed out).
//   - a known festival: the app opens E5 on it in the Festivals tab (`festivalId` set, no notice);
//   - an id the catalog does not know, or a festival address that is not valid (empty id, odd characters, query,
//     fragment, extra path): « Ce festival n'est plus dans l'app », nothing opens, and the source is not asked about
//     an invalid address;
//   - the source failing for another reason (offline...): E5 opens anyway, it shows its own loading error and retry;
//   - any other URL, a friend link included, is not ours: `open` answers false and shows nothing, so the app routes it
//     elsewhere (`FriendLinkOpener`).
// Assumed API (EFData, next to `FriendLinkOpener`; `RootView.onOpenURL` tries both, sets tab = .festivals when `festivalId`):
//   @MainActor @Observable public final class FestivalLinkOpener {
//     public init(source: any FestivalSource)
//     public static func handles(_ url: URL) -> Bool                  // scheme espritfestivalier + host festival, working or dead
//     public private(set) var festivalId: Festival.ID?                // set: open E5 on it
//     public private(set) var notice: String?                         // « Ce festival n'est plus dans l'app »
//     @discardableResult public func open(_ url: URL) async -> Bool   // false: not a festival link
//     public func dismiss()                                           // festivalId and notice back to nil
//   }

private struct OfflineSource: FestivalSource {
    func festivals(updatedSince: Date?) async throws -> [Festival] { throw URLError(.notConnectedToInternet) }
    func festival(id: Festival.ID) async throws -> FestivalDetail { throw URLError(.notConnectedToInternet) }
}

private let gone = "Ce festival n'est plus dans l'app"

private func url(_ text: String) -> URL { URL(string: text)! }

@MainActor
@Suite struct FestivalLinkOpenerTests {
    private func opener(_ source: any FestivalSource = MockFestivalSource()) -> FestivalLinkOpener {
        FestivalLinkOpener(source: source)
    }

    // MARK: handles

    @Test func aFestivalAddressIsHandled() {
        #expect(FestivalLinkOpener.handles(url("espritfestivalier://festival/hellfest")))
        #expect(FestivalLinkOpener.handles(url("espritfestivalier://festival/")))
        #expect(FestivalLinkOpener.handles(url("EspritFestivalier://festival/hellfest")))
    }

    @Test(arguments: [
        "espritfestivalier://ami/DEMO0001", "https://festival/hellfest", "otherapp://festival/hellfest",
        "espritfestivalier://festivals/hellfest", "https://example.org",
    ])
    func anythingElseIsNotHandled(_ text: String) {
        #expect(!FestivalLinkOpener.handles(url(text)))
    }

    @Test func theTwoOpenersNeverClaimTheSameAddress() {
        for text in ["espritfestivalier://festival/hellfest", "espritfestivalier://ami/DEMO0001"] {
            #expect(FestivalLinkOpener.handles(url(text)) != FriendLinkOpener.handles(url(text)), "\(text)")
        }
    }

    // MARK: a known festival

    @Test func aKnownFestivalOpensItsSheet() async throws {
        let known = try #require(try await MockFestivalSource().festivals(updatedSince: nil).first)
        let opener = opener()

        let handled = await opener.open(url("espritfestivalier://festival/\(known.id)"))

        #expect(handled)
        #expect(opener.festivalId == known.id)
        #expect(opener.notice == nil)
    }

    @Test func everyDemoFestivalOpens() async throws {
        let all = try await MockFestivalSource().festivals(updatedSince: nil)
        try #require(!all.isEmpty)
        for festival in all {
            let opener = opener()
            await opener.open(url("espritfestivalier://festival/\(festival.id)"))
            #expect(opener.festivalId == festival.id, "\(festival.id)")
        }
    }

    @Test func theLinkTheShareTextHoldsOpensTheSameFestival() async throws {
        let known = try #require(try await MockFestivalSource().festivals(updatedSince: nil).first)
        let link = try #require(FestivalLink(id: known.id))
        let opener = opener()

        await opener.open(link.url)

        #expect(opener.festivalId == known.id)
    }

    // MARK: a festival that is gone, or a bad address

    @Test func anUnknownFestivalSaysItIsNotInTheAppAnymore() async {
        let opener = opener()

        let handled = await opener.open(url("espritfestivalier://festival/no-such-festival"))

        #expect(handled)
        #expect(opener.festivalId == nil)
        #expect(opener.notice == gone)
    }

    @Test(arguments: [
        "espritfestivalier://festival", "espritfestivalier://festival/", "espritfestivalier://festival/ab%20cd",
        "espritfestivalier://festival/hellfest?x=1", "espritfestivalier://festival/hellfest#top",
        "espritfestivalier://festival/hellfest/extra",
    ])
    func aBadAddressSaysTheSameAndOpensNothing(_ text: String) async {
        let opener = opener()

        let handled = await opener.open(url(text))

        #expect(handled)
        #expect(opener.festivalId == nil)
        #expect(opener.notice == gone)
    }

    @Test func aBadAddressDoesNotAskTheSource() async {
        // The offline source would make E5 open if it were asked.
        let opener = opener(OfflineSource())

        await opener.open(url("espritfestivalier://festival/ab%20cd"))

        #expect(opener.festivalId == nil)
        #expect(opener.notice == gone)
    }

    // MARK: the source fails

    @Test func aSourceThatFailsStillOpensTheSheetWhichShowsItsOwnError() async {
        let opener = opener(OfflineSource())

        let handled = await opener.open(url("espritfestivalier://festival/hellfest"))

        #expect(handled)
        #expect(opener.festivalId == "hellfest")
        #expect(opener.notice == nil)
    }

    // MARK: not ours

    @Test(arguments: [
        "espritfestivalier://ami/DEMO0001", "https://esprit-festivalier.fr/festival/hellfest", "otherapp://festival/hellfest",
    ])
    func anotherUrlIsNotHandledAndShowsNothing(_ text: String) async {
        let opener = opener()

        let handled = await opener.open(url(text))

        #expect(!handled)
        #expect(opener.festivalId == nil)
        #expect(opener.notice == nil)
    }

    // MARK: one link after another, and closing

    @Test func aDeadLinkAfterAGoodOneClearsTheFestival() async {
        let opener = opener()
        await opener.open(url("espritfestivalier://festival/hellfest"))

        await opener.open(url("espritfestivalier://festival/no-such-festival"))

        #expect(opener.festivalId == nil)
        #expect(opener.notice == gone)
    }

    @Test func aGoodLinkAfterADeadOneClearsTheNotice() async {
        let opener = opener()
        await opener.open(url("espritfestivalier://festival/no-such-festival"))

        await opener.open(url("espritfestivalier://festival/hellfest"))

        #expect(opener.festivalId == "hellfest")
        #expect(opener.notice == nil)
    }

    @Test func anotherUrlLeavesWhatIsOpenAlone() async {
        let opener = opener()
        await opener.open(url("espritfestivalier://festival/hellfest"))

        await opener.open(url("espritfestivalier://ami/DEMO0001"))

        #expect(opener.festivalId == "hellfest")
    }

    @Test func dismissingForgetsTheFestivalAndTheNotice() async {
        let opener = opener()
        await opener.open(url("espritfestivalier://festival/hellfest"))
        opener.dismiss()
        #expect(opener.festivalId == nil)

        await opener.open(url("espritfestivalier://festival/no-such-festival"))
        opener.dismiss()
        #expect(opener.notice == nil)
    }
}
