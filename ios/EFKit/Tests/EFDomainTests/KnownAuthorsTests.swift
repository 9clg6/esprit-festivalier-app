import Foundation
import Testing
import EFDomain

// STORY-057 (FR-029, ADR-007 "Crédits photo -> auteur"): a photo credit that names a known author opens
// their page; otherwise the caption stays text. The captions below are the real ones of the site's articles
// (fixtures of EFDataTests), except where said.
// Assumed API (EFDomain): struct KnownAuthors: Sendable, Equatable {
//     init()
//     mutating func learn(slug: String, name: String)
//     mutating func learn(_ author: AuthorRef)         // signatures, author boxes, cards already read
//     func name(forSlug: String) -> String?
//     func slug(forName: String) -> String?            // case and accents ignored
//     func slug(inCaption: String) -> String?
// }
// Rules pinned: the whole name must be in the caption, as whole words, case and accents ignored; nothing
// otherwise (no first name alone, no handle such as @manoverso, no guess).
// Not pinned (open): which author wins when a caption names two; whether the index is kept on disk.

@Suite struct KnownAuthorsTests {
    private func known(_ names: String...) -> KnownAuthors {
        var index = KnownAuthors()
        for name in names {
            index.learn(slug: name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
                .replacingOccurrences(of: " ", with: "-"), name: name)
        }
        return index
    }

    // MARK: - slug <-> name

    @Test func aLearnedAuthorIsFoundByItsSlugAndByItsName() {
        let index = known("Mano Le Bris")

        #expect(index.name(forSlug: "mano-le-bris") == "Mano Le Bris")
        #expect(index.slug(forName: "Mano Le Bris") == "mano-le-bris")
    }

    @Test func theNameLookupIgnoresCaseAndAccents() {
        var index = KnownAuthors()
        index.learn(slug: "chloe-magron", name: "Chloé Magron")

        #expect(index.slug(forName: "CHLOE MAGRON") == "chloe-magron")
        #expect(index.slug(forName: "chloé magron") == "chloe-magron")
    }

    @Test func anAuthorRefTeachesTheIndex() {
        var index = KnownAuthors()
        index.learn(AuthorRef(slug: "marlo-kerleroux", name: "Marlo Kerleroux", avatarURL: nil, bio: nil))

        #expect(index.name(forSlug: "marlo-kerleroux") == "Marlo Kerleroux")
    }

    @Test func anUnknownAuthorIsNilBothWays() {
        let index = known("Mano Le Bris")

        #expect(index.name(forSlug: "marlo-kerleroux") == nil)
        #expect(index.slug(forName: "Marlo Kerleroux") == nil)
        #expect(KnownAuthors().slug(forName: "") == nil)
    }

    // MARK: - Captions (real ones)

    @Test func theRealCoverCreditOfTheOrelsanReportNamesItsAuthor() {
        let index = known("Mano Le Bris")

        #expect(index.slug(inCaption: "Orelsan / Mano Le Bris @manoverso") == "mano-le-bris")
    }

    @Test func caseAndAccentsAreIgnored() {
        let index = known("Chloé Magron")

        #expect(index.slug(inCaption: "La Warzone - Chloé Magron") == "chloe-magron")
        #expect(index.slug(inCaption: "la warzone - CHLOE MAGRON") == "chloe-magron")
        #expect(known("Chloe Magron").slug(inCaption: "La Warzone - Chloé Magron") == "chloe-magron")
    }

    @Test func aHandleAloneIsNotAGuess() {
        let index = known("Mano Le Bris")

        #expect(index.slug(inCaption: "Orelsan @manoverso") == nil)
        #expect(index.slug(inCaption: "@manoverso") == nil)
        #expect(known("Marlo Kerleroux").slug(inCaption: "Concert @marlokerleroux") == nil)
    }

    @Test func creditsOfOtherPeopleStayText() {
        let index = known("Mano Le Bris", "Marlo Kerleroux", "Chloé Magron")

        for caption in [
            "Vald @odieuxboby", "Marguerite - ©MG", "Christophe Maé -  (c)Mr Brainwash", "C. Brule",
            "Solidays 2024 - Kobayashi_photos", "We Love Green 2025 - Mathieu Foucher", "Terres du son"
        ] {
            #expect(index.slug(inCaption: caption) == nil, "\(caption)")
        }
    }

    @Test func aFirstNameAloneIsNotEnough() {
        let index = known("Mano Le Bris", "Marlo Kerleroux")

        #expect(index.slug(inCaption: "Marlo en concert") == nil)
        #expect(index.slug(inCaption: "Mano / Le Bris") == nil)
    }

    @Test func onlyWholeWordsCount() {
        let index = known("Mano Le Bris")

        #expect(index.slug(inCaption: "Romano Le Bris") == nil)
        #expect(index.slug(inCaption: "Mano Le Brisson") == nil)
    }

    @Test func punctuationAroundTheNameIsFine() {
        let index = known("Marlo Kerleroux")

        for caption in [
            "Marlo Kerleroux", "(c) Marlo Kerleroux", "Photo : Marlo Kerleroux, Paris", "Solidays/Marlo Kerleroux",
            "Marlo Kerleroux.", "© Marlo  Kerleroux"
        ] {
            #expect(index.slug(inCaption: caption) == "marlo-kerleroux", "\(caption)")
        }
    }

    @Test func nothingIsKnownNothingIsLinked() {
        #expect(KnownAuthors().slug(inCaption: "Orelsan / Mano Le Bris @manoverso") == nil)
        #expect(known("Mano Le Bris").slug(inCaption: "") == nil)
        #expect(known("Mano Le Bris").slug(inCaption: "   ") == nil)
    }

    @Test func aBlankNameNeverMatchesAnything() {
        var index = KnownAuthors()
        index.learn(slug: "inconnu", name: "")
        index.learn(slug: "espace", name: "  ")

        #expect(index.slug(inCaption: "Orelsan / Mano Le Bris @manoverso") == nil)
        #expect(index.slug(inCaption: "") == nil)
    }
}
