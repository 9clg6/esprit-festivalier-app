import Foundation

/// When a festival happens: exact dates, or only the season the open data gives. Never both, never neither.
public enum FestivalTiming: Sendable, Hashable, Codable {
    case dates(start: Date, end: Date)
    case period(Period)

    /// The season of the open-data list, in calendar order.
    public enum Period: String, CaseIterable, Sendable, Hashable, Codable {
        case avantSaison = "avant-saison"
        case saison
        case apresSaison = "apres-saison"

        public var label: String {
            switch self {
            case .avantSaison: "Janvier – mai"
            case .saison: "Juin – août"
            case .apresSaison: "Septembre – décembre"
            }
        }
    }

    private enum CodingKeys: String, CodingKey { case startDate, endDate, period }

    /// Flat, like the contract: `startDate` + `endDate`, or `period`.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let start = try values.decodeIfPresent(Date.self, forKey: .startDate)
        let end = try values.decodeIfPresent(Date.self, forKey: .endDate)
        let period = try values.decodeIfPresent(Period.self, forKey: .period)
        switch (start, end, period) {
        case let (start?, end?, nil): self = .dates(start: start, end: end)
        case let (nil, nil, period?): self = .period(period)
        default:
            throw DecodingError.dataCorrupted(.init(
                codingPath: decoder.codingPath,
                debugDescription: "Expected startDate and endDate, or period, not both"))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .dates(let start, let end):
            try values.encode(start, forKey: .startDate)
            try values.encode(end, forKey: .endDate)
        case .period(let period): try values.encode(period, forKey: .period)
        }
    }
}
