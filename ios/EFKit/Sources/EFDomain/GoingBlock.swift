import Foundation

/// E5 block "Qui y va": the button, the friends who go and the total (FR-037, FR-043). nil once the festival is over.
public struct GoingBlock: Sendable, Equatable {
    /// The button's state.
    public let isGoing: Bool
    /// What sits under the button; nil: nothing to show (never "0 y vont").
    public let totalText: String?
    /// "Lea y va", "Lea et Tom y vont", "Lea, Tom et 3 autres amis y vont"; nil: no friend named.
    public let friendsText: String?
    /// The first three friends: the avatars.
    public let avatarNames: [String]
    /// The friends line and the total, read as one sentence; nil: nothing to read.
    public let accessibilityLabel: String?
    /// Simulated friends or total are on screen: the `DemoCaption` goes under the block.
    public let showsDemoData: Bool

    public init?(festival: Festival, isGoing: Bool, participants: Participants?, now: Date) {
        guard !festival.hasEnded(at: now) else { return nil }
        self.isGoing = isGoing
        let total = Self.text(total: participants?.total, isGoing: isGoing)
        let names = participants?.friends.map(\.displayName) ?? []
        let friends = Self.friendsLine(names)
        totalText = total
        friendsText = friends
        avatarNames = Array(names.prefix(3))
        let spoken = [friends, total].compactMap { $0 }
        accessibilityLabel = spoken.isEmpty ? nil : spoken.joined(separator: ". ")
        showsDemoData = participants?.isDemo == true && !spoken.isEmpty
    }

    private static func friendsLine(_ names: [String]) -> String? {
        switch names.count {
        case 0: return nil
        case 1: return "\(names[0]) y va"
        case 2: return "\(names[0]) et \(names[1]) y vont"
        default:
            let others = names.count - 2
            let plural = others > 1 ? "s" : ""
            return "\(names[0]), \(names[1]) et \(others) autre\(plural) ami\(plural) y vont"
        }
    }

    /// The total line, also E17's (the festival may be over there: no `GoingBlock`).
    public static func text(total: Int?, isGoing: Bool) -> String? {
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
