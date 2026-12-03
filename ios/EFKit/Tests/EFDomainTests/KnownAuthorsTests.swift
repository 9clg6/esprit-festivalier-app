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
// Two known authors in one caption: the first in the caption's order. The index lives in memory only.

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

        #expect(index.slug(inCaption: "Orelsan / Mano Le Bris @manoverso") == "mano-le-bris", "control")
        #expect(index.slug(inCaption: "Orelsan @manoverso") == nil)
        #expect(index.slug(inCaption: "@manoverso") == nil)
        #expect(known("Marlo Kerleroux").slug(inCaption: "Concert @marlokerleroux") == nil)
    }

    @Test func creditsOfOtherPeopleStayText() {
        let index = known("Mano Le Bris", "Marlo Kerleroux", "Chloé Magron")

        #expect(index.slug(inCaption: "Vald / Mano Le Bris") == "mano-le-bris", "control")
        for caption in [
            "Vald @odieuxboby", "Marguerite - ©MG", "Christophe Maé -  (c)Mr Brainwash", "C. Brule",
            "Solidays 2024 - Kobayashi_photos", "We Love Green 2025 - Mathieu Foucher", "Terres du son"
        ] {
            #expect(index.slug(inCaption: caption) == nil, "\(caption)")
        }
    }

    @Test func aFirstNameAloneIsNotEnough() {
        let index = known("Mano Le Bris", "Marlo Kerleroux")

        #expect(index.slug(inCaption: "Marlo Kerleroux en concert") == "marlo-kerleroux", "control")
        #expect(index.slug(inCaption: "Marlo en concert") == nil)
        #expect(index.slug(inCaption: "Mano / Le Bris") == nil)
    }

    @Test func onlyWholeWordsCount() {
        let index = known("Mano Le Bris")

        #expect(index.slug(inCaption: "Photo Mano Le Bris") == "mano-le-bris", "control")
        #expect(index.slug(inCaption: "Romano Le Bris") == nil)
        #expect(index.slug(inCaption: "Mano Le Brisson") == nil)
    }

    @Test(arguments: [
        "Jean-Marc Dupont", "Photo : Jean-Marc Dupont", "Jean\u{2011}Marc Dupont", "d'Marc Dupont", "d\u{2019}Marc Dupont",
        "Marc Dupont-Durand", "Marc Dupont\u{2019}s band"
    ])
    func aNameGluedToAnotherByAHyphenOrAnApostropheIsAnotherPerson(_ caption: String) {
        var index = KnownAuthors()
        index.learn(slug: "marc-dupont", name: "Marc Dupont")

        #expect(index.slug(inCaption: caption) == nil, "\(caption)")
    }

    @Test(arguments: [
        "Photo : Marc Dupont", "Marc Dupont / Festival", "(c) Marc Dupont", "La Warzone - Marc Dupont",
        "Marc Dupont, Paris", "\u{00A9}Marc Dupont", "Festival\u{00A0}: Marc Dupont", "Marc Dupont."
    ])
    func aWholeNameStillLinksAfterTheStricterBoundaries(_ caption: String) {
        var index = KnownAuthors()
        index.learn(slug: "marc-dupont", name: "Marc Dupont")

        #expect(index.slug(inCaption: caption) == "marc-dupont", "\(caption)")
    }

    @Test func aHyphenatedKnownNameLinksToItselfNotToItsSuffix() {
        var index = KnownAuthors()
        index.learn(slug: "marc-dupont", name: "Marc Dupont")
        index.learn(slug: "jean-marc-dupont", name: "Jean-Marc Dupont")

        #expect(index.slug(inCaption: "Photo : Jean-Marc Dupont") == "jean-marc-dupont")
        #expect(index.slug(inCaption: "Photo : Marc Dupont") == "marc-dupont")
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

    @Test func aCaptionNamingTwoAuthorsGivesTheFirstInCaptionOrder() {
        let index = known("Mano Le Bris", "Marlo Kerleroux")

        #expect(index.slug(inCaption: "Mano Le Bris et Marlo Kerleroux") == "mano-le-bris")
        #expect(index.slug(inCaption: "Marlo Kerleroux / Mano Le Bris") == "marlo-kerleroux")
        #expect(known("Marlo Kerleroux", "Mano Le Bris").slug(inCaption: "Mano Le Bris, Marlo Kerleroux")
            == "mano-le-bris", "not the learning order")
    }

    @Test func atTheSamePositionTheLongestNameWinsWhateverTheDictionaryOrder() {
        // "Sébastien Martinez" is a whole-word prefix of "Sébastien Martinez Cerisier": both match at the
        // same place. Fresh indices every time, in both learning orders and with both slug orders, so that
        // an implementation that depends on the order of a dictionary fails reliably, not by luck.
        for round in 0..<200 {
            var index = KnownAuthors()
            let shortSlug = round.isMultiple(of: 3) ? "a-court" : "z-court"
            let longSlug = round.isMultiple(of: 3) ? "z-long" : "a-long"
            if round.isMultiple(of: 2) {
                index.learn(slug: shortSlug, name: "Sébastien Martinez")
                index.learn(slug: longSlug, name: "Sébastien Martinez Cerisier")
            } else {
                index.learn(slug: longSlug, name: "Sébastien Martinez Cerisier")
                index.learn(slug: shortSlug, name: "Sébastien Martinez")
            }

            #expect(index.slug(inCaption: "Photo : Sébastien Martinez Cerisier") == longSlug, "round \(round)")
            #expect(index.slug(inCaption: "Sébastien Martinez / Sébastien Martinez Cerisier") == shortSlug)
            #expect(index.slug(inCaption: "Sébastien Martinez, photo") == shortSlug)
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
        index.learn(slug: "mano-le-bris", name: "Mano Le Bris")

        #expect(index.slug(inCaption: "Orelsan / Mano Le Bris @manoverso") == "mano-le-bris", "only the real name")
        #expect(index.slug(inCaption: "Vald @odieuxboby") == nil)
        #expect(index.slug(inCaption: "") == nil)
    }
}
