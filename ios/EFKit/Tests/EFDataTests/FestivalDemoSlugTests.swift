import Foundation
import Testing
import EFDomain
import EFData

// STORY-056, FR-028: every demo festival opens E5 from the address of its page on the site, and one slug never
// opens two festivals. Uses `Festival.matches(siteSlug:)` (FestivalSiteSlugTests).

@Suite struct FestivalDemoSlugTests {
    private func demoFestivals() async throws -> [Festival] {
        let festivals = try await MockFestivalSource().festivals(updatedSince: nil)
        try #require(festivals.count >= 5, "the demo has too few festivals")
        return festivals
    }

    private func siteSlug(of page: URL) -> String? {
        if case .festival(let slug) = SiteLink(url: page) { slug } else { nil }
    }

    @Test func everyDemoFestivalHoldsItsAddressOnTheSite() async throws {
        for festival in try await demoFestivals() {
            let page = try #require(festival.pageURL, "\(festival.id) has no page address")
            #expect(siteSlug(of: page) != nil, "\(festival.id): \(page) is not /festival/<slug>/")
        }
    }

    @Test func everyDemoFestivalIsFoundFromItsPageAddress() async throws {
        let festivals = try await demoFestivals()

        for festival in festivals {
            let page = try #require(festival.pageURL)
            let slug = try #require(siteSlug(of: page))
            #expect(festivals.contains { $0.id == festival.id && $0.matches(siteSlug: slug) }, "\(festival.id) is not found")
        }
    }

    @Test func aSlugOpensOneFestivalAtMost() async throws {
        let festivals = try await demoFestivals()

        for festival in festivals {
            let page = try #require(festival.pageURL)
            let slug = try #require(siteSlug(of: page))
            #expect(festivals.filter { $0.matches(siteSlug: slug) }.map(\.id) == [festival.id], "\(slug) is ambiguous")
            #expect(festivals.filter { $0.matches(siteSlug: festival.id) }.map(\.id) == [festival.id], "\(festival.id) is ambiguous")
        }
    }

    @Test func theSlugsOfTheLiveSiteFindTheirDemoFestival() async throws {
        let festivals = try await demoFestivals()

        #expect(festivals.first { $0.matches(siteSlug: "les-vieilles-charrues") }?.id == "vieilles-charrues")
        #expect(festivals.first { $0.matches(siteSlug: "les-eurockeennes-de-belfort") }?.id == "eurockeennes")
        #expect(festivals.first { $0.matches(siteSlug: "hellfest") }?.id == "hellfest")
    }

    @Test func aFestivalOutsideTheCatalogueIsNotFound() async throws {
        let festivals = try await demoFestivals()

        #expect(!festivals.contains { $0.matches(siteSlug: "golden-coast") })
    }
}
