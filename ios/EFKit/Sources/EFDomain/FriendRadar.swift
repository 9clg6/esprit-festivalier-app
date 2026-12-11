import Foundation

/// How near a friend is, never in meters (STORY-089, docs/radar-de-potes-cadrage-2026-12-09.md §3). Closest first.
public enum ProximityLevel: Sendable, Equatable, CaseIterable {
    case veryClose, close, nearby, outOfRange

    public var title: String {
        switch self {
        case .veryClose: "Tout près"
        case .close: "Proche"
        case .nearby: "Dans le coin"
        case .outOfRange: "Hors de portée"
        }
    }

    fileprivate var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}

public enum ProximityTrend: Sendable, Equatable {
    case warmer, colder, steady

    public var title: String {
        switch self {
        case .warmer: "Plus chaud"
        case .colder: "Plus froid"
        case .steady: "Stable"
        }
    }
}

/// One reading of one friend.
public struct RadarSighting: Sendable, Equatable {
    public let friend: SocialProfile
    public let level: ProximityLevel
    public let date: Date

    public init(friend: SocialProfile, level: ProximityLevel, at date: Date) {
        self.friend = friend
        self.level = level
        self.date = date
    }
}

public struct RadarEntry: Sendable, Equatable {
    public let friend: SocialProfile
    /// From the latest reading.
    public let level: ProximityLevel
    /// Latest reading against the one before; nil with one reading, or out of range.
    public let trend: ProximityTrend?
    /// Only out of range: « vu il y a 4 min ».
    public let lastSeenText: String?
    /// « Léa, tout près, plus chaud ».
    public let accessibilityLabel: String
}

public struct FriendRadar: Sendable, Equatable {
    /// Sorted by proximity, then by name; out of range last, the most recently seen first.
    public let entries: [RadarEntry]
    /// Simulated readings are on screen: the demo caption goes with them.
    public let showsDemoData: Bool

    public init(sightings: [RadarSighting], now: Date, isDemo: Bool) {
        let byFriend = Dictionary(grouping: sightings, by: \.friend.id).values
        let rows = byFriend.map { Self.row(Array($0), now: now) }
        entries = rows.sorted {
            let (a, b) = ($0.entry, $1.entry)
            if a.level != b.level { return a.level.rank < b.level.rank }
            if a.level == .outOfRange, $0.lastInRange != $1.lastInRange {
                return ($0.lastInRange ?? .distantPast) > ($1.lastInRange ?? .distantPast)
            }
            return a.friend.displayName.localizedCaseInsensitiveCompare(b.friend.displayName) == .orderedAscending
        }.map(\.entry)
        showsDemoData = isDemo && !entries.isEmpty
    }

    /// Simulated readings, the same for the same friends: the last one is out of range (« vu il y a 4 min »), the
    /// others go round the three levels in range in the order given, and their trend goes round too.
    public static func demo(friends: [SocialProfile], now: Date) -> FriendRadar {
        let inRange = ProximityLevel.allCases.filter { $0 != .outOfRange }
        let sightings = friends.enumerated().flatMap { index, friend -> [RadarSighting] in
            if index == friends.count - 1 {
                return [
                    RadarSighting(friend: friend, level: .nearby, at: now.addingTimeInterval(-240)),
                    RadarSighting(friend: friend, level: .outOfRange, at: now)
                ]
            }
            let rank = index % inRange.count
            let before = [rank + 1, rank, rank - 1][index % 3]
            return [
                RadarSighting(friend: friend, level: inRange[min(max(before, 0), inRange.count - 1)],
                              at: now.addingTimeInterval(-30)),
                RadarSighting(friend: friend, level: inRange[rank], at: now)
            ]
        }
        return FriendRadar(sightings: sightings, now: now, isDemo: true)
    }

    private static func row(_ readings: [RadarSighting], now: Date) -> (entry: RadarEntry, lastInRange: Date?) {
        let ordered = readings.sorted { $0.date < $1.date }
        let latest = ordered[ordered.count - 1]
        let lastInRange = ordered.last { $0.level != .outOfRange }?.date
        var trend: ProximityTrend?
        var lastSeen: String?
        if latest.level == .outOfRange {
            lastSeen = lastInRange.map { seenText(now.timeIntervalSince($0)) }
        } else if ordered.count > 1 {
            let before = ordered[ordered.count - 2].level.rank
            trend = latest.level.rank < before ? .warmer : (latest.level.rank > before ? .colder : .steady)
        }
        let detail = trend?.title ?? lastSeen
        let label = [latest.friend.displayName, latest.level.title.lowercased(), detail?.lowercasedFirst]
            .compactMap { $0 }.joined(separator: ", ")
        let entry = RadarEntry(
            friend: latest.friend, level: latest.level, trend: trend, lastSeenText: lastSeen, accessibilityLabel: label)
        return (entry, lastInRange)
    }

    private static func seenText(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        if minutes < 1 { return "vu à l'instant" }
        return minutes < 60 ? "vu il y a \(minutes) min" : "vu il y a \(minutes / 60) h"
    }
}

private extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}
