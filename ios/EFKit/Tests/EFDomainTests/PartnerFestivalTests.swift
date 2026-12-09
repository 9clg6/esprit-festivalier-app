import Foundation
import Testing
import EFDomain

// STORY-094 « Festivals partenaires (données simulées) », decided by Clément on 2026-12-09.
// Need: a festival can be a partner, with optional extras: a short offer (title + detail + optional URL), extra
// photos, a richer « À propos ». A non-partner is unchanged. « À la une · Partenaires » on the Festivals screen
// shows only partners; nothing when there is none.
// Assumed API (EFDomain, new file PartnerExtras.swift):
//   enum PartnerTier: String, Sendable, Codable, Hashable, CaseIterable   mirrors the site's partnership tiers
//        (GET esprit-festivalier.fr/api/public/partnerships): editorial = "editorial" (free), miseEnAvant =
//        "mise-en-avant" (250 EUR, à la une), reseaux = "reseaux" (400 EUR), jeuConcours = "jeu-concours" (450 EUR);
//        isPaid: false for editorial only; an unknown id decodes as .editorial (never breaks the catalog)
//   struct PartnerOffer: Sendable, Codable, Hashable { title: String; detail: String; url: URL?;
//                                                      init(title:detail:url: = nil) }
//   struct PartnerExtras: Sendable, Codable, Hashable { tier: PartnerTier; offer: PartnerOffer?; extraPhotos: [URL]; about: String?;
//                                                       init(tier: = .miseEnAvant, offer: = nil, extraPhotos: = [], about: = nil) }
//   Festival.partner: PartnerExtras?   (init parameter `partner:` last, default nil; JSON key "partner", optional)
//   Festival.isPartner: Bool           (partner?.tier.isPaid == true: no extras needed; `editorial` = a normal festival)
//   FestivalList.partners(from: [Festival], now: Date) -> [Festival]
// Decisions specified here (open to the owner): the cards show the partners not ended before `now`, soonest start
// first, then name (same order as the list); a festival that is over has no card.

private func iso(_ text: String) -> Date { try! Date(text, strategy: .iso8601) }

private let now = iso("2026-12-09T12:00:00+01:00")

private func festival(
    _ id: String, from start: String = "2027-07-01T00:00:00+02:00", to end: String = "2027-07-03T23:59:00+02:00",
    partner: PartnerExtras? = nil
) -> Festival {
    Festival(
        id: id, name: id, city: "Rennes", latitude: 48.11, longitude: -1.68, startDate: iso(start), endDate: iso(end),
        website: URL(string: "https://example.org")!, description: "", partner: partner)
}

@Suite struct PartnerFestivalModelTests {
    @Test func aFestivalIsNotAPartnerByDefault() {
        #expect(festival("a").partner == nil)
        #expect(!festival("a").isPartner)
    }

    @Test func aFestivalWithPartnerExtrasIsAPartner() {
        let offer = PartnerOffer(title: "-10 % sur les billets", detail: "Jusqu'au 31 mars", url: URL(string: "https://example.org/offre"))
        let partner = festival("a", partner: PartnerExtras(offer: offer, extraPhotos: [URL(string: "https://example.org/p.jpg")!], about: "Notre histoire"))
        #expect(partner.isPartner)
        #expect(partner.partner?.offer == offer)
        #expect(partner.partner?.extraPhotos.count == 1)
        #expect(partner.partner?.about == "Notre histoire")
    }

    @Test func aPartnerWithoutAnyExtraIsStillAPartner() {
        let bare = festival("a", partner: PartnerExtras())
        #expect(bare.isPartner)
        #expect(bare.partner?.offer == nil)
        #expect(bare.partner?.extraPhotos == [])
        #expect(bare.partner?.about == nil)
    }

    @Test func onlyPaidTiersMakeAPartner() {
        for tier in PartnerTier.allCases {
            #expect(festival("a", partner: PartnerExtras(tier: tier)).isPartner == (tier != .editorial), "\(tier)")
        }
    }

    @Test func tiersUseTheSitesIds() {
        #expect(PartnerTier.allCases.map(\.rawValue).sorted() == ["editorial", "jeu-concours", "mise-en-avant", "reseaux"])
        #expect(PartnerTier.miseEnAvant.rawValue == "mise-en-avant")
        #expect(PartnerTier.jeuConcours.rawValue == "jeu-concours")
    }

    @Test func anOfferDoesNotNeedAnURL() {
        #expect(PartnerOffer(title: "Camping offert", detail: "Sur présentation de l'appli").url == nil)
    }
}

@Suite struct PartnerFestivalCodingTests {
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    private func json(partner: String?) -> Data {
        let extra = partner.map { ",\"partner\":\($0)" } ?? ""
        return Data("""
        {"id":"x","name":"X","city":"Rennes","latitude":48.1,"longitude":-1.6,
         "startDate":"2027-07-01T00:00:00+02:00","endDate":"2027-07-03T23:59:00+02:00",
         "website":"https://example.org","description":"d"\(extra)}
        """.utf8)
    }

    @Test func dataWithoutAPartnerKeyDecodesAsANonPartner() throws {
        let decoded = try decoder.decode(Festival.self, from: json(partner: nil))
        #expect(decoded.partner == nil)
    }

    @Test func aPartnerObjectDecodesWithItsOffer() throws {
        let partner = """
        {"tier":"mise-en-avant","offer":{"title":"-10 %","detail":"Jusqu'au 31 mars","url":"https://example.org/offre"},
         "extraPhotos":["https://example.org/a.jpg"],"about":"Texte du festival"}
        """
        let decoded = try decoder.decode(Festival.self, from: json(partner: partner))
        #expect(decoded.partner?.offer == PartnerOffer(title: "-10 %", detail: "Jusqu'au 31 mars", url: URL(string: "https://example.org/offre")))
        #expect(decoded.partner?.extraPhotos == [URL(string: "https://example.org/a.jpg")!])
        #expect(decoded.partner?.about == "Texte du festival")
    }

    @Test func aPartnerObjectNeedsOnlyItsTier() throws {
        let decoded = try decoder.decode(Festival.self, from: json(partner: "{\"tier\":\"reseaux\"}"))
        #expect(decoded.isPartner)
        #expect(decoded.partner?.tier == .reseaux)
        #expect(decoded.partner?.extraPhotos == [])
    }

    @Test func theEditorialTierDecodesAsANormalFestival() throws {
        let decoded = try decoder.decode(Festival.self, from: json(partner: "{\"tier\":\"editorial\"}"))
        #expect(!decoded.isPartner)
    }

    @Test func anUnknownTierDoesNotBreakTheCatalogAndIsNotAPartner() throws {
        let decoded = try decoder.decode(Festival.self, from: json(partner: "{\"tier\":\"platinum\"}"))
        #expect(!decoded.isPartner)
    }

    @Test func aPartnerSurvivesAnEncodeDecodeRoundTrip() throws {
        let original = festival("a", partner: PartnerExtras(offer: PartnerOffer(title: "T", detail: "D"), about: "A"))
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let back = try decoder.decode(Festival.self, from: encoder.encode(original))
        #expect(back.partner == original.partner)
    }
}

@Suite struct PartnerCardsOrderTests {
    @Test func onlyPartnersGetACard() {
        let list = [festival("a"), festival("b", partner: PartnerExtras()), festival("c")]
        #expect(FestivalList.partners(from: list, now: now).map(\.id) == ["b"])
    }

    @Test func anEditorialFestivalGetsNoCard() {
        let list = [festival("a", partner: PartnerExtras(tier: .editorial)), festival("b", partner: PartnerExtras(tier: .jeuConcours))]
        #expect(FestivalList.partners(from: list, now: now).map(\.id) == ["b"])
    }

    @Test func noPartnerNoCard() {
        #expect(FestivalList.partners(from: [festival("a"), festival("b")], now: now).isEmpty)
        #expect(FestivalList.partners(from: [], now: now).isEmpty)
    }

    @Test func partnersAreSortedBySoonestStartThenName() {
        let list = [
            festival("late", from: "2027-08-01T00:00:00+02:00", to: "2027-08-02T00:00:00+02:00", partner: PartnerExtras()),
            festival("zebra", from: "2027-06-01T00:00:00+02:00", to: "2027-06-02T00:00:00+02:00", partner: PartnerExtras()),
            festival("alpha", from: "2027-06-01T00:00:00+02:00", to: "2027-06-02T00:00:00+02:00", partner: PartnerExtras())
        ]
        #expect(FestivalList.partners(from: list, now: now).map(\.id) == ["alpha", "zebra", "late"])
    }

    @Test func aPartnerThatIsOverHasNoCard() {
        let list = [
            festival("over", from: "2026-11-01T00:00:00+01:00", to: "2026-11-03T23:59:00+01:00", partner: PartnerExtras()),
            festival("ongoing", from: "2026-12-08T00:00:00+01:00", to: "2026-12-10T23:59:00+01:00", partner: PartnerExtras())
        ]
        #expect(FestivalList.partners(from: list, now: now).map(\.id) == ["ongoing"])
    }
}
