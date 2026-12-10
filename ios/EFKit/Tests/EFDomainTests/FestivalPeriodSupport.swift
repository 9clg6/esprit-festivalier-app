import Foundation
import EFDomain

// Shared by the "festival without dates" specs (decision of 2026-12-10).
// Assumed API (EFDomain):
//   enum FestivalTiming: Sendable, Hashable, Codable {
//     case dates(start: Date, end: Date)
//     case period(Period)                       // dates XOR period: no other state exists
//     enum Period: String, CaseIterable, Sendable, Hashable, Codable { case avantSaison = "avant-saison", saison, apresSaison = "apres-saison"
//       var label: String }                      // "Janvier – mai", "Juin – août", "Septembre – décembre"
//   }
//   Festival.timing: FestivalTiming            (replaces startDate/endDate as the stored state)
//   Festival.init(id:name:city:region:latitude:longitude:timing:website:description:imageURL:imageCredit:genres:
//                 pageURL:ticketURL:partner:)   website: URL? = nil, description: String? = nil
//   The old init(... startDate:endDate:website:description ...) stays as a convenience (builds `.dates`), so the
//   existing specs keep compiling.

let periodParis: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    calendar.locale = Locale(identifier: "fr_FR")
    return calendar
}()

func periodDate(_ iso: String) -> Date { try! Date(iso, strategy: .iso8601) }

/// Wednesday 25 November 2026, noon in Paris.
let periodNow = periodDate("2026-11-25T12:00:00+01:00")

/// A festival known only by its season: no dates, no website, no description.
func periodFestival(
    _ id: String, _ period: FestivalTiming.Period = .saison, partner: PartnerExtras? = nil
) -> Festival {
    Festival(
        id: id, name: id, city: "Ville", latitude: 48, longitude: 2, timing: .period(period), partner: partner)
}

func datedFestival(
    _ id: String, from start: String, to end: String, partner: PartnerExtras? = nil
) -> Festival {
    Festival(
        id: id, name: id, city: "Ville", latitude: 48, longitude: 2,
        timing: .dates(start: periodDate(start), end: periodDate(end)), partner: partner)
}
