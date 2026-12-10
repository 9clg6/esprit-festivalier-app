import Foundation
import Testing
import EFDomain

// STORY-030 « Mesure d'audience anonyme » (FR-026, NFR-005), what the server (`POST /v1/events`) will get.
// Architecture "Mesure d'audience": `festival_view`, `favorite_add`, `ticket_click`, `discount_use` with the
// festivalId and the day, `article_view` with the article key and the day; no user id, no device id.
// Assumed API (EFDomain):
//   struct AudienceEvent: Sendable, Codable, Hashable {
//     enum Kind: String, Sendable, Codable, CaseIterable {   // raw values are the wire names
//       case festivalView = "festival_view", favoriteAdd = "favorite_add", ticketClick = "ticket_click",
//            discountUse = "discount_use", articleView = "article_view" }
//     let type: Kind; let festivalId: Festival.ID?; let articleId: ArticleKey?; let day: String
//     static func festival(_ kind: Kind, _ id: Festival.ID, day: String) -> AudienceEvent
//     static func article(_ key: ArticleKey, day: String) -> AudienceEvent   // kind .articleView
//     static func encodeBatch(_ events: [AudienceEvent]) throws -> Data     // {"events":[...]}
//   }
//   protocol AudienceSender: Sendable { func send(_ events: [AudienceEvent]) async throws }
// Decisions: a festival event encodes to exactly `type`, `festivalId`, `day`; an article event to exactly
// `type`, `articleId` (the number of ADR-007), `day`; `day` is "yyyy-MM-dd" (Paris day, no time of day).

private func object(_ event: AudienceEvent) throws -> [String: Any] {
    let data = try JSONEncoder().encode(event)
    return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
}

@Suite struct AudienceEventTests {
    @Test(arguments: [
        (AudienceEvent.Kind.festivalView, "festival_view"), (.favoriteAdd, "favorite_add"),
        (.ticketClick, "ticket_click"), (.discountUse, "discount_use"), (.articleView, "article_view")
    ])
    func eachEventHasItsWireName(kind: AudienceEvent.Kind, name: String) {
        #expect(kind.rawValue == name)
    }

    @Test func thereAreFiveKindsAndNoOther() {
        #expect(AudienceEvent.Kind.allCases.count == 5)
    }

    @Test(arguments: [AudienceEvent.Kind.festivalView, .favoriteAdd, .ticketClick, .discountUse])
    func aFestivalEventCarriesTheFestivalAndTheDayAndNothingElse(kind: AudienceEvent.Kind) throws {
        let json = try object(.festival(kind, "hellfest-2026", day: "2026-06-19"))

        #expect(json.count == 3)
        #expect(json["type"] as? String == kind.rawValue)
        #expect(json["festivalId"] as? String == "hellfest-2026")
        #expect(json["day"] as? String == "2026-06-19")
    }

    @Test func anArticleEventCarriesTheArticleNumberAndTheDayAndNothingElse() throws {
        let json = try object(.article(ArticleKey(rawValue: "10675"), day: "2026-11-25"))

        #expect(json.count == 3)
        #expect(json["type"] as? String == "article_view")
        #expect(json["articleId"] as? String == "10675")
        #expect(json["day"] as? String == "2026-11-25")
    }

    @Test func noEventNamesAUserADeviceOrATimeOfDay() throws {
        let forbidden = ["userId", "user", "deviceId", "device", "installId", "idfa", "idfv", "timestamp", "time", "date", "at"]
        let events = AudienceEvent.Kind.allCases.map { kind in
            kind == .articleView ? AudienceEvent.article(ArticleKey(rawValue: "1"), day: "2026-11-25")
                : AudienceEvent.festival(kind, "f", day: "2026-11-25")
        }
        for event in events {
            let json = try object(event)
            #expect(Set(json.keys).isDisjoint(with: forbidden), "\(json.keys)")
            #expect((json["day"] as? String)?.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil)
        }
    }

    @Test func aBatchIsOneObjectWithAnEventsList() throws {
        let data = try AudienceEvent.encodeBatch([
            .festival(.festivalView, "a", day: "2026-06-19"), .article(ArticleKey(rawValue: "7"), day: "2026-06-19")
        ])

        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let events = try #require(json["events"] as? [[String: Any]])
        #expect(json.count == 1)
        #expect(events.map { $0["type"] as? String } == ["festival_view", "article_view"])
    }

    @Test func anEventRoundTrips() throws {
        let event = AudienceEvent.festival(.discountUse, "f", day: "2026-06-19")

        let data = try JSONEncoder().encode(event)

        #expect(try JSONDecoder().decode(AudienceEvent.self, from: data) == event)
    }
}
