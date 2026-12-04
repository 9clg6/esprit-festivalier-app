import Foundation

/// E5 block "Qui y va", reduced to the button and the total (FR-037, FR-043). nil once the festival is over.
public struct GoingBlock: Sendable, Equatable {
    /// The button's state.
    public let isGoing: Bool
    /// What sits under the button; nil: nothing to show (never "0 y vont").
    public let totalText: String?

    public init?(festival: Festival, isGoing: Bool, participants: Participants?, now: Date) {
        guard festival.endDate >= now else { return nil }
        self.isGoing = isGoing
        totalText = Self.text(total: participants?.total, isGoing: isGoing)
    }

    private static func text(total: Int?, isGoing: Bool) -> String? {
        guard let total, total > 1 else {
            // One person is me, or the only other one; no counter yet shows only my own state.
            return isGoing ? "Tu y vas" : (total == 1 ? "1 personne y va" : nil)
        }
        guard total > 999 else { return "\(total) y vont" }
        let thousands = (Double(total) / 1000).formatted(
            .number.precision(.fractionLength(0...1)).locale(Locale(identifier: "fr_FR")))
        return "\(thousands) k y vont"
    }
}
