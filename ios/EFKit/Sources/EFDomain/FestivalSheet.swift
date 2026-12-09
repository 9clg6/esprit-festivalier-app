import Foundation

/// What the festival sheet (E5) says, ready to draw: tiles, invitation line, « Qui y va » row, lineup avatars and
/// day cards (STORY-093). The SwiftUI view only draws it.
public struct FestivalSheet: Sendable, Equatable {
    public enum Tile: Sendable, Equatable {
        case tickets(URL)
        case going(isOn: Bool)
        case directions
        case website(URL)
    }

    public struct WhoGoes: Sendable, Equatable {
        public let text: String
        /// The first three friends.
        public let avatarNames: [String]
        public let accessibilityLabel: String
        /// Simulated friends or total are on screen: the demo caption goes under the row.
        public let showsDemoData: Bool
    }

    public struct ArtistAvatar: Sendable, Equatable, Identifiable {
        public let id: Artist.ID
        public let name: String
        public let initials: String
        public let photo: ArtistPhoto?
    }

    public struct DayCard: Sendable, Equatable {
        public let date: Date
        /// « jeu. 17 juin ».
        public let label: String
        /// The two sets starting latest that festival day, latest first.
        public let headliners: [String]
        /// « + 3 concerts »; nil when nothing else plays.
        public let moreText: String?
    }

    /// The partner part of a paid-tier festival (STORY-094); nil for a normal one.
    public struct Partner: Sendable, Equatable {
        /// « Partenaire », before and after the festival.
        public let label: String
        /// The offer row; nil without offer or with a blank title. Its link is kept only if http(s).
        public let offer: PartnerOffer?
        public let extraPhotos: [URL]
        public let aboutText: String?
    }

    /// Always in the order tickets, going, directions, website; an absent tile is left out.
    public let tiles: [Tile]
    /// « Léa t'invite »; nil without invitation.
    public let invitationText: String?
    public let whoGoes: WhoGoes?
    /// The first eight artists.
    public let artistAvatars: [ArtistAvatar]
    /// « 12 artistes » (the whole lineup); nil: no section.
    public let artistCountText: String?
    public let dayCards: [DayCard]
    public let partner: Partner?

    public init(
        detail: FestivalDetail, artists: [Artist], participants: Participants?, isGoing: Bool,
        invitation: InvitationCardContent?, calendar: Calendar, now: Date
    ) {
        let festival = detail.festival
        let isOver = festival.endDate < now
        var tiles: [Tile] = []
        if let tickets = TicketLink.url(for: festival) { tiles.append(.tickets(tickets)) }
        if !isOver { tiles.append(.going(isOn: isGoing)) }
        tiles.append(.directions)
        if ["http", "https"].contains(festival.website.scheme?.lowercased()) {
            tiles.append(.website(festival.website))
        }
        self.tiles = tiles

        invitationText = invitation.map { Self.invitationText(names: $0.inviters.map(\.displayName)) }
        whoGoes = isOver ? nil : Self.whoGoes(participants, isGoing: isGoing)

        artistAvatars = artists.prefix(8).map {
            ArtistAvatar(id: $0.id, name: $0.name, initials: Self.initials($0.name), photo: $0.photo)
        }
        artistCountText = artists.isEmpty ? nil : "\(artists.count) artiste\(artists.count > 1 ? "s" : "")"
        dayCards = Self.dayCards(detail, artists: artists, calendar: calendar)
        partner = festival.isPartner ? festival.partner.map(Self.partner) : nil
    }

    private static func isWeb(_ url: URL) -> Bool { ["http", "https"].contains(url.scheme?.lowercased()) }

    private static func partner(_ extras: PartnerExtras) -> Partner {
        let offer = extras.offer.flatMap { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
            .map { PartnerOffer(title: $0.title, detail: $0.detail, url: $0.url.flatMap { isWeb($0) ? $0 : nil }) }
        let about = extras.about?.trimmingCharacters(in: .whitespacesAndNewlines)
        return Partner(
            label: "Partenaire", offer: offer, extraPhotos: extras.extraPhotos.filter(isWeb),
            aboutText: about?.isEmpty == false ? about : nil)
    }

    private static func invitationText(names: [String]) -> String {
        switch names.count {
        case 0, 1: return "\(names.first ?? "") t'invite"
        case 2: return "\(names[0]) et \(names[1]) t'invitent"
        default:
            let others = names.count - 2
            let plural = others > 1 ? "s" : ""
            return "\(names[0]), \(names[1]) et \(others) autre\(plural) ami\(plural) t'invitent"
        }
    }

    private static func whoGoes(_ participants: Participants?, isGoing: Bool) -> WhoGoes? {
        let names = participants?.friends.map(\.displayName) ?? []
        let text: String
        if let first = names.first {
            let others = max((participants?.total ?? 0) - 1, names.count - 1)
            text = switch others {
            case 0: "\(first) y va"
            case 1: "\(first) et 1 autre y vont"
            default: "\(first) et \(others) autres y vont"
            }
        } else if let total = GoingBlock.text(total: participants?.total, isGoing: isGoing) {
            text = total
        } else {
            return nil
        }
        return WhoGoes(
            text: text, avatarNames: Array(names.prefix(3)), accessibilityLabel: text,
            showsDemoData: participants?.isDemo == true)
    }

    /// First letter of each of the first two words, uppercased.
    private static func initials(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).prefix(2).compactMap(\.first)
            .map { String($0).uppercased() }.joined()
    }

    private static func dayCards(_ detail: FestivalDetail, artists: [Artist], calendar: Calendar) -> [DayCard] {
        let names = Dictionary(artists.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = calendar.locale ?? Locale(identifier: "fr_FR")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "EEE d MMMM"
        return Timetable(detail, calendar: calendar).days.map { day in
            let sets = day.stages.flatMap(\.performances).sorted { ($0.start, $0.id) > ($1.start, $1.id) }
            let headliners = sets.compactMap { names[$0.artistId] }.prefix(2)
            let more = sets.count - headliners.count
            return DayCard(
                date: day.date, label: formatter.string(from: day.date), headliners: Array(headliners),
                moreText: more > 0 ? "+ \(more) concert\(more > 1 ? "s" : "")" : nil)
        }
    }
}
