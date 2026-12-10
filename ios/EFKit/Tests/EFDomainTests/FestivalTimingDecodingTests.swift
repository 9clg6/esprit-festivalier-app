import Foundation
import Testing
import EFDomain

// Decision 2026-12-10: the real catalogue has 3,258 festivals, 115 with dates; the others only have `period`
// ("avant-saison" Jan-May, "saison" Jun-Aug, "apres-saison" Sep-Dec), and `website` / `description` are often
// missing. The contract (contracts/snapshot/*.schema.json) says: both exact dates, or a period, never both.
// Fixtures are copied from ~/esprit-festivalier/snapshot/v1 (hellfest dated, 100-mil-v-ault period only).

private let decoder: JSONDecoder = {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return decoder
}()

private func festival(_ json: String) throws -> Festival {
    try decoder.decode(Festival.self, from: Data(json.utf8))
}

private let datedIndexEntry = """
{"id":"hellfest","name":"Hellfest","city":"Clisson","region":"Pays de la Loire","latitude":47.09583,\
"longitude":-1.26806,"startDate":"2027-06-17T00:00:00+02:00","endDate":"2027-06-20T23:59:00+02:00",\
"genres":["Rock / Metal"],"imageURL":"https://esprit-festivalier.fr/media/2026/10/capture-d-ecran-2026-10-29-a-22.52.28-cf9efcb3.png?w=1280"}
"""

private let periodIndexEntry = """
{"id":"100-mil-v-ault","name":"100 Mil V'Ault","city":"Ault","region":"Hauts-de-France","latitude":50.0925488309,\
"longitude":1.44717519345,"period":"avant-saison","genres":["Chanson","variété française","Pop","Indie"]}
"""

private let periodDetailFile = """
{"festival":{"name":"100 Mil V'Ault","city":"Ault","latitude":50.0925488309,"longitude":1.44717519345,\
"period":"avant-saison","genres":["Chanson","variété française","Pop"],"ids":{"ministry":"FEST_80039_457"},\
"sources":[{"name":"Liste des festivals en France","producer":"Ministère de la Culture",\
"url":"https://www.data.gouv.fr/fr/datasets/liste-des-festivals-en-france/","updatedAt":"2026-12-10T08:52:26Z"}],\
"region":"Hauts-de-France","id":"100-mil-v-ault"},"stages":[],"performances":[]}
"""

private let datedDetailFile = """
{"festival":{"id":"hellfest","name":"Hellfest","city":"Clisson","region":"Pays de la Loire","latitude":47.09583,\
"longitude":-1.26806,"startDate":"2027-06-17T00:00:00+02:00","endDate":"2027-06-20T23:59:00+02:00",\
"website":"https://www.hellfest.fr/","description":"Festival rock et metal à Clisson.",\
"genres":["Rock / Metal"],"pageURL":"https://esprit-festivalier.fr/festival/hellfest/",\
"ticketURL":"https://tickets.hellfest.fr/","ids":{"ministry":"FEST_44043_1700"}},\
"stages":[{"id":"hellfest-mainstage-1","festivalId":"hellfest","name":"Mainstage 1"}],"performances":[]}
"""

@Suite struct FestivalTimingDecodingTests {
    @Test func anIndexEntryWithOnlyAPeriodDecodes() throws {
        let decoded = try festival(periodIndexEntry)

        #expect(decoded.id == "100-mil-v-ault")
        #expect(decoded.timing == .period(.avantSaison))
        #expect(decoded.website == nil)
        #expect(decoded.description == nil)
        #expect(decoded.region == "Hauts-de-France")
    }

    @Test func anIndexEntryWithDatesStillDecodesWithItsDates() throws {
        let decoded = try festival(datedIndexEntry)

        #expect(decoded.timing == .dates(
            start: periodDate("2027-06-17T00:00:00+02:00"), end: periodDate("2027-06-20T23:59:00+02:00")))
        #expect(decoded.website == nil)
        #expect(decoded.description == nil)
    }

    @Test func eachPeriodOfTheContractDecodes() throws {
        for (raw, expected) in [
            ("avant-saison", FestivalTiming.Period.avantSaison), ("saison", .saison), ("apres-saison", .apresSaison)
        ] {
            let json = periodIndexEntry.replacingOccurrences(of: "avant-saison", with: raw)
            #expect(try festival(json).timing == .period(expected), "\(raw)")
        }
    }

    @Test func aPeriodOutsideTheContractIsRefused() {
        let json = periodIndexEntry.replacingOccurrences(of: "avant-saison", with: "hiver")
        #expect(throws: DecodingError.self) { try festival(json) }
    }

    @Test func aFestivalWithNeitherDatesNorPeriodIsRefused() {
        let json = periodIndexEntry.replacingOccurrences(of: "\"period\":\"avant-saison\",", with: "")
        #expect(throws: DecodingError.self) { try festival(json) }
    }

    @Test func aFestivalWithBothDatesAndPeriodIsRefused() {
        let json = periodIndexEntry.replacingOccurrences(
            of: "\"period\":\"avant-saison\"",
            with: "\"period\":\"saison\",\"startDate\":\"2027-06-17T00:00:00+02:00\",\"endDate\":\"2027-06-20T23:59:00+02:00\"")
        #expect(throws: DecodingError.self) { try festival(json) }
    }

    @Test func aFestivalWithOnlyOneDateIsRefused() {
        let json = periodIndexEntry.replacingOccurrences(
            of: "\"period\":\"avant-saison\"", with: "\"startDate\":\"2027-06-17T00:00:00+02:00\"")
        #expect(throws: DecodingError.self) { try festival(json) }
    }

    @Test func aDetailFileWithOnlyAPeriodDecodes() throws {
        let detail = try decoder.decode(FestivalDetail.self, from: Data(periodDetailFile.utf8))

        #expect(detail.festival.timing == .period(.avantSaison))
        #expect(detail.festival.website == nil)
        #expect(detail.festival.description == nil)
        #expect(detail.stages.isEmpty)
        #expect(detail.performances.isEmpty)
    }

    @Test func aDetailFileWithDatesStillDecodesWithItsWebsiteAndDescription() throws {
        let detail = try decoder.decode(FestivalDetail.self, from: Data(datedDetailFile.utf8))

        #expect(detail.festival.timing == .dates(
            start: periodDate("2027-06-17T00:00:00+02:00"), end: periodDate("2027-06-20T23:59:00+02:00")))
        #expect(detail.festival.website == URL(string: "https://www.hellfest.fr/"))
        #expect(detail.festival.description == "Festival rock et metal à Clisson.")
        #expect(detail.stages.map(\.name) == ["Mainstage 1"])
    }

    @Test func aPeriodFestivalEncodesLikeTheContract() throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601

        let object = try #require(
            try JSONSerialization.jsonObject(with: encoder.encode(periodFestival("a", .apresSaison))) as? [String: Any])

        #expect(object["period"] as? String == "apres-saison")
        #expect(object["startDate"] == nil)
        #expect(object["endDate"] == nil)
    }

    @Test func aDatedFestivalEncodesLikeTheContract() throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601

        let object = try #require(try JSONSerialization.jsonObject(
            with: encoder.encode(datedFestival("a", from: "2027-06-17T00:00:00+02:00", to: "2027-06-20T23:59:00+02:00")))
            as? [String: Any])

        #expect(object["startDate"] is String)
        #expect(object["endDate"] is String)
        #expect(object["period"] == nil)
    }

    @Test func bothKindsSurviveAnEncodeDecodeRoundTrip() throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let originals = [
            periodFestival("a", .saison),
            datedFestival("b", from: "2027-06-17T00:00:00+02:00", to: "2027-06-20T23:59:00+02:00")
        ]

        for original in originals {
            #expect(try decoder.decode(Festival.self, from: encoder.encode(original)) == original)
        }
    }
}

@Suite struct FestivalPeriodLabelTests {
    // The text rows and cards show where the dates are shown for a dated festival.
    @Test func eachPeriodReadsAsItsMonths() {
        #expect(FestivalTiming.Period.avantSaison.label == "Janvier – mai")
        #expect(FestivalTiming.Period.saison.label == "Juin – août")
        #expect(FestivalTiming.Period.apresSaison.label == "Septembre – décembre")
    }
}
