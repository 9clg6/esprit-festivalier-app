import Foundation

/// What the timetable page (E6, STORY-097) says, ready to draw: day chips, then the selected day's stages.
/// The SwiftUI view only draws it.
public struct TimetablePage: Sendable, Equatable {
    public struct DayChip: Sendable, Equatable {
        public let date: Date
        /// « Jeu ».
        public let label: String
        /// « jeudi 17 juin ».
        public let accessibilityLabel: String
        public let isSelected: Bool
    }

    public struct Slot: Sendable, Equatable, Identifiable {
        public let id: Performance.ID
        public let artistId: Artist.ID
        public let artistName: String
        /// « 22:45–00:45 ».
        public let timeText: String
        public let isPicked: Bool
        public let isNow: Bool
        /// Artists of the other picked sets overlapping on another stage, by start.
        public let conflictNames: [String]
    }

    public struct StageGroup: Sendable, Equatable, Identifiable {
        public let id: Stage.ID
        public let name: String
        public let slots: [Slot]
    }

    public let days: [DayChip]
    /// Of the selected day, in the festival's stage order; a stage with nothing to show is left out.
    public let stages: [StageGroup]
    /// Shown instead of the stages when « Seulement mes concerts » leaves nothing that day.
    public let emptyText: String?

    public init(
        detail: FestivalDetail, artists: [Artist], picks: Set<Performance.ID>, onlyMine: Bool,
        selectedDay: Date?, calendar: Calendar, now: Date
    ) {
        let timetable = Timetable(detail, calendar: calendar)
        let today = Timetable.festivalDay(of: now, calendar: calendar)
        let dates = timetable.days.map(\.date)
        let selected = [selectedDay, today].lazy.compactMap { $0 }.first(where: dates.contains) ?? dates.first

        let short = Self.formatter("EEE", calendar)
        let long = Self.formatter("EEEE d MMMM", calendar)
        days = dates.map { date in
            let text = short.string(from: date).replacingOccurrences(of: ".", with: "")
            return DayChip(
                date: date, label: text.prefix(1).uppercased() + text.dropFirst(),
                accessibilityLabel: long.string(from: date), isSelected: date == selected)
        }

        let names = Dictionary(artists.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let conflicts = timetable.conflicts(in: picks)
        let playing = Set(timetable.nowPlaying(at: now).map(\.id))
        let time = Self.formatter("HH:mm", calendar)
        stages = (timetable.days.first { $0.date == selected }?.stages ?? []).compactMap { group in
            let slots = group.performances.filter { !onlyMine || picks.contains($0.id) }.map { set in
                Slot(
                    id: set.id, artistId: set.artistId, artistName: names[set.artistId] ?? "Artiste à confirmer",
                    timeText: "\(time.string(from: set.start))–\(time.string(from: set.end))",
                    isPicked: picks.contains(set.id), isNow: playing.contains(set.id),
                    conflictNames: (conflicts[set.id] ?? []).map { names[$0.artistId] ?? "un autre concert" })
            }
            return slots.isEmpty ? nil : StageGroup(id: group.stage.id, name: group.stage.name, slots: slots)
        }
        emptyText = onlyMine && stages.isEmpty ? "Aucun concert coché ce jour-là. Touche ☆ pour en ajouter." : nil
    }

    private static func formatter(_ format: String, _ calendar: Calendar) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = calendar.locale
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = format
        return formatter
    }
}
