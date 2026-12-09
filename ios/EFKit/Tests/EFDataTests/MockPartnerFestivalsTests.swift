import Foundation
import Testing
import EFDomain
import EFData

// STORY-094: 2 to 3 demo festivals are partners (simulated data, captioned as demo by the screens); the others,
// and everything a production source builds, are not. Decision: the partners are Les Eurockéennes, Les
// Francofolies and Les Vieilles Charrues; Hellfest stays a non-partner (the STORY-093 flows use it as the plain
// sheet) and Trans Musicales is over. Each partner has an offer (title, detail, https link); the offer does not
// say anything that engages the real festival (the screens caption it as demo).

private let paris: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    calendar.locale = Locale(identifier: "fr_FR")
    return calendar
}()

private let now = try! Date("2026-12-09T12:00:00+01:00", strategy: .iso8601)

@Suite struct MockPartnerFestivalsTests {
    private func festivals() async throws -> [Festival] {
        try await MockFestivalSource().festivals(updatedSince: nil)
    }

    @Test func twoOrThreeDemoFestivalsArePartners() async throws {
        let partners = try await festivals().filter(\.isPartner)
        #expect((2...3).contains(partners.count), "\(partners.map(\.id))")
    }

    @Test func thePartnersAreEurockeennesFrancofoliesAndVieillesCharrues() async throws {
        let ids = try await festivals().filter(\.isPartner).map(\.id).sorted()
        #expect(ids == ["eurockeennes", "francofolies", "vieilles-charrues"])
    }

    @Test func everyDemoPartnerHasAPaidTier() async throws {
        for festival in try await festivals().filter(\.isPartner) {
            #expect(festival.partner?.tier != .editorial, "\(festival.id)")
        }
    }

    @Test func hellfestAndTransMusicalesAreNotPartners() async throws {
        let all = try await festivals()
        #expect(all.first { $0.id == "hellfest" }?.isPartner == false)
        #expect(all.first { $0.id == "trans-musicales" }?.isPartner == false)
    }

    @Test func theCardsShowThePartnersSoonestFirst() async throws {
        let ids = FestivalList.partners(from: try await festivals(), now: now).map(\.id)
        #expect(ids == ["eurockeennes", "francofolies", "vieilles-charrues"])
    }

    @Test func everyDemoPartnerHasAnOfferWithAnHttpsLink() async throws {
        for festival in try await festivals().filter(\.isPartner) {
            let offer = try #require(festival.partner?.offer, "\(festival.id) has no offer")
            #expect(!offer.title.trimmingCharacters(in: .whitespaces).isEmpty, "\(festival.id) title")
            #expect(!offer.detail.trimmingCharacters(in: .whitespaces).isEmpty, "\(festival.id) detail")
            #expect(offer.url?.scheme == "https", "\(festival.id) \(String(describing: offer.url))")
        }
    }

    @Test func theDetailOfAPartnerKeepsItsPartnerExtras() async throws {
        let detail = try await MockFestivalSource().festival(id: "eurockeennes")
        #expect(detail.festival.isPartner)
        #expect(FestivalSheet(
            detail: detail, artists: [], participants: nil, isGoing: false, invitation: nil, calendar: paris, now: now
        ).partner?.label == "Partenaire")
    }

    @Test func theDetailOfANonPartnerHasNoPartnerPart() async throws {
        let detail = try await MockFestivalSource().festival(id: "hellfest")
        #expect(FestivalSheet(
            detail: detail, artists: [], participants: nil, isGoing: false, invitation: nil, calendar: paris, now: now
        ).partner == nil)
    }
}
