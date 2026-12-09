import Foundation

/// The text of E5's « Partager » (STORY-085): the festival, its dates and city, « J'y vais ! » when I go, the link.
/// No friend data goes in (ADR-008). At most 200 characters: the name is cut, never the dates or the link.
public enum FestivalShare {
    private static let limit = 200

    /// `dates` is the text the screen already shows (`FestivalDates.text(from:to:)`).
    public static func text(for festival: Festival, dates: String, isGoing: Bool) -> String {
        let rest = ["\(dates) · \(festival.city)"]
            + (isGoing ? ["J'y vais !"] : [])
            + [FestivalLink(id: festival.id)?.url.absoluteString].compactMap { $0 }
        let tail = "\n" + rest.joined(separator: "\n")
        let room = limit - tail.count
        var name = festival.name
        if name.count > room {
            name = String(name.prefix(max(room - 1, 0))).trimmingCharacters(in: .whitespaces) + "…"
        }
        return name + tail
    }
}
