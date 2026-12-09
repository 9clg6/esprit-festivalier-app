import Foundation
import Testing
import EFDomain

// STORY-085 « Partager un festival » (decision of 2026-12-04). E5 has a « Partager » toolbar button that opens the iOS
// share sheet with one text. The text is a pure function (no friend data goes in, so none can come out: friends-only
// visibility, ADR-008 — no friend name, no count of friends):
//   - names the festival, says its dates and its city;
//   - says « J'y vais ! » when I go; says nothing about my plans otherwise (neutral);
//   - holds the festival link `espritfestivalier://festival/<id>` exactly once, and no other address;
//   - is 200 characters or fewer, whatever the lengths of the name and the city: the name is cut (with « … »), the
//     link and the dates are never cut.
// Assumed API (EFDomain):
//   public enum FestivalShare {
//     /// `dates` is the text the screen already shows (`FestivalDates.text(from:to:)` in EFDesign, which EFDomain
//     /// cannot import): "13–15 juin 2027".
//     public static func text(for festival: Festival, dates: String, isGoing: Bool) -> String
//   }

private let dates = "17–20 juin 2027"

private func shared(
    id: String = "hellfest", name: String = "Hellfest", city: String = "Clisson", isGoing: Bool = false,
    dates: String = dates
) -> String {
    let festival = Festival(
        id: id, name: name, city: city, latitude: 47.09, longitude: -1.28,
        startDate: Date(timeIntervalSince1970: 1_800_000_000), endDate: Date(timeIntervalSince1970: 1_800_200_000),
        website: URL(string: "https://www.hellfest.fr/")!, description: "",
        pageURL: URL(string: "https://www.esprit-festivalier.fr/festival/hellfest")!,
        ticketURL: URL(string: "https://tickets.example.org/hellfest")!)
    return FestivalShare.text(for: festival, dates: dates, isGoing: isGoing)
}

private func occurrences(of part: String, in text: String) -> Int {
    text.components(separatedBy: part).count - 1
}

@Suite struct FestivalShareTests {
    @Test func theTextNamesTheFestivalItsDatesAndItsCity() {
        let text = shared()

        #expect(text.contains("Hellfest"))
        #expect(text.contains(dates))
        #expect(text.contains("Clisson"))
    }

    @Test func theTextHoldsTheFestivalLinkOnce() {
        let text = shared(id: "vieilles-charrues")

        #expect(occurrences(of: "espritfestivalier://festival/vieilles-charrues", in: text) == 1)
    }

    @Test func theFestivalLinkIsTheOnlyAddress() {
        let text = shared()

        #expect(occurrences(of: "://", in: text) == 1)
        #expect(!text.contains("http"))
    }

    @Test func whenIGoTheTextSaysSo() {
        #expect(shared(isGoing: true).contains("J'y vais !"))
    }

    @Test func whenIDoNotGoTheTextSaysNothingOfMyPlans() {
        let text = shared(isGoing: false)

        #expect(!text.contains("J'y vais"))
        #expect(!text.contains("y vais"))
        #expect(!text.contains("Tu y vas"))
    }

    @Test func goingOrNotTheTextStillNamesTheFestivalAndHoldsTheLink() {
        for isGoing in [true, false] {
            let text = shared(isGoing: isGoing)
            #expect(text.contains("Hellfest"), "isGoing \(isGoing)")
            #expect(occurrences(of: "espritfestivalier://festival/hellfest", in: text) == 1, "isGoing \(isGoing)")
        }
    }

    @Test(arguments: [true, false])
    func theTextIsAtMostTwoHundredCharacters(_ isGoing: Bool) {
        #expect(shared(isGoing: isGoing).count <= 200)
        #expect(shared(
            id: "les-rencontres-trans-musicales-de-rennes", name: "Les Rencontres Trans Musicales", city: "Rennes",
            isGoing: isGoing, dates: "3–7 décembre 2027").count <= 200)
    }

    @Test(arguments: [true, false])
    func aVeryLongNameIsCutButTheDatesAndTheLinkStay(_ isGoing: Bool) {
        let name = String(repeating: "Festival des musiques actuelles ", count: 8)
        let city = "Saint-Rémy-lès-Chevreuse-en-Haute-Provence-Alpes"

        let text = shared(name: name, city: city, isGoing: isGoing)

        #expect(text.count <= 200)
        #expect(text.contains("Festival des musiques"))
        #expect(text.contains(dates))
        #expect(occurrences(of: "espritfestivalier://festival/hellfest", in: text) == 1)
        #expect(isGoing == text.contains("J'y vais !"))
    }

    @Test func theTextIsTheSameForTheSameInput() {
        #expect(shared(isGoing: true) == shared(isGoing: true))
    }
}
