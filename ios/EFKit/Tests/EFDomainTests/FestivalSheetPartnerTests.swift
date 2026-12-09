import Foundation
import Testing
import EFDomain

// STORY-094, E5 premium: the partner sheet is the 093 sheet plus a « Partenaire » label and the offer as ONE plain
// row (icon, text, chevron; no gradient card, no gold border), optional extra photos and a richer « À propos ».
// A non-partner sheet is the 093 sheet unchanged.
// Assumed API (EFDomain, in FestivalSheet.swift; the init is unchanged, it reads `detail.festival.partner`):
//   FestivalSheet.partner: FestivalSheet.Partner?   nil for a non-partner
//   FestivalSheet.Partner { label: String            « Partenaire »
//                           offer: PartnerOffer?     the row; nil when the partner has no offer, or a blank title
//                           extraPhotos: [URL]       as given (https/http only)
//                           aboutText: String? }     the partner's « À propos », trimmed; nil when blank
// Decisions specified here (open to the owner): the offer's URL is kept only if http or https (else the row is
// there but opens nothing: `url == nil`, no chevron); the partner label is the same before and after the festival.

private let paris: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    calendar.locale = Locale(identifier: "fr_FR")
    return calendar
}()

private let now = try! Date("2026-12-09T12:00:00+01:00", strategy: .iso8601)

private func sheet(partner: PartnerExtras?, isGoing: Bool = false) -> FestivalSheet {
    let festival = Festival(
        id: "p", name: "P", city: "Clisson", latitude: 47.09, longitude: -1.28,
        startDate: try! Date("2027-06-17T00:00:00+02:00", strategy: .iso8601),
        endDate: try! Date("2027-06-20T23:59:00+02:00", strategy: .iso8601),
        website: URL(string: "https://www.example.org/")!, description: "",
        ticketURL: URL(string: "https://tickets.example.org/"), partner: partner)
    return FestivalSheet(
        detail: FestivalDetail(festival: festival, stages: [], performances: []), artists: [], participants: nil,
        isGoing: isGoing, invitation: nil, calendar: paris, now: now)
}

@Suite struct FestivalSheetPartnerTests {
    @Test func aNonPartnerSheetHasNoPartnerPart() {
        #expect(sheet(partner: nil).partner == nil)
    }

    @Test func anEditorialFestivalGetsTheNormalSheet() {
        #expect(sheet(partner: PartnerExtras(tier: .editorial, offer: PartnerOffer(title: "T", detail: "D"))).partner == nil)
    }

    @Test func everyPaidTierGetsThePartnerSheet() {
        for tier in PartnerTier.allCases where tier != .editorial {
            #expect(sheet(partner: PartnerExtras(tier: tier)).partner != nil, "\(tier)")
        }
    }

    @Test func aNonPartnerSheetIsTheSameAsBefore() {
        let plain = sheet(partner: nil)
        let partner = sheet(partner: PartnerExtras(offer: PartnerOffer(title: "T", detail: "D")))
        #expect(plain.tiles == partner.tiles, "the partner sheet keeps the four tiles")
    }

    @Test func aPartnerSheetCarriesThePartenaireLabel() throws {
        #expect(try #require(sheet(partner: PartnerExtras()).partner).label == "Partenaire")
    }

    @Test func theOfferIsOnePlainRowWithTitleDetailAndLink() throws {
        let offer = PartnerOffer(title: "-10 % sur les billets", detail: "Jusqu'au 31 mars", url: URL(string: "https://example.org/offre"))
        let partner = try #require(sheet(partner: PartnerExtras(offer: offer)).partner)
        #expect(partner.offer == offer)
    }

    @Test func aPartnerWithoutOfferHasNoOfferRow() throws {
        #expect(try #require(sheet(partner: PartnerExtras(about: "x")).partner).offer == nil)
    }

    @Test func anOfferWithABlankTitleIsNotShown() throws {
        let blank = PartnerExtras(offer: PartnerOffer(title: "  ", detail: "D"))
        #expect(try #require(sheet(partner: blank).partner).offer == nil)
    }

    @Test func anOfferLinkThatIsNotHttpOpensNothing() throws {
        let odd = PartnerExtras(offer: PartnerOffer(title: "T", detail: "D", url: URL(string: "javascript:alert(1)")))
        let offer = try #require(sheet(partner: odd).partner?.offer)
        #expect(offer.title == "T")
        #expect(offer.url == nil)
    }

    @Test func anOfferWithoutLinkStaysAReadOnlyRow() throws {
        let offer = try #require(sheet(partner: PartnerExtras(offer: PartnerOffer(title: "T", detail: "D"))).partner?.offer)
        #expect(offer.url == nil)
    }

    @Test func extraPhotosComeAsGiven() throws {
        let photos = [URL(string: "https://example.org/1.jpg")!, URL(string: "https://example.org/2.jpg")!]
        #expect(try #require(sheet(partner: PartnerExtras(extraPhotos: photos)).partner).extraPhotos == photos)
    }

    @Test func theRicherAboutIsTrimmedAndAbsentWhenBlank() throws {
        #expect(try #require(sheet(partner: PartnerExtras(about: "  Notre histoire.\n")).partner).aboutText == "Notre histoire.")
        #expect(try #require(sheet(partner: PartnerExtras(about: "   ")).partner).aboutText == nil)
        #expect(try #require(sheet(partner: PartnerExtras()).partner).aboutText == nil)
    }
}
