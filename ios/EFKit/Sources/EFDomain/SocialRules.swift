import Foundation

/// A friendship: an unordered pair, stored once (ADR-008 §3, rule 2). Nobody is their own friend (rule 1).
public struct FriendPair: Hashable, Sendable {
    private let low: SocialProfile.ID
    private let high: SocialProfile.ID

    public init?(_ a: SocialProfile.ID, _ b: SocialProfile.ID) {
        guard a != b else { return nil }
        (low, high) = a < b ? (a, b) : (b, a)
    }
}

/// The social invariants of ADR-008 §3 as pure functions: no storage, so the mock service
/// applies them today and the Worker will later (rule numbers in the comments).
public enum SocialRules {
    /// A directed request or block.
    public struct Edge: Hashable, Sendable {
        public let from: SocialProfile.ID
        public let to: SocialProfile.ID

        public init(from: SocialProfile.ID, to: SocialProfile.ID) {
            self.from = from
            self.to = to
        }
    }

    public enum RequestOutcome: Equatable, Sendable { case created, alreadyPending, becomesFriendship }

    private static let reservedPseudos: Set<String> = ["admin", "espritfestivalier", "moderation", "support"]

    /// 1.
    public static func canTarget(_ other: SocialProfile.ID, me: SocialProfile.ID) -> Bool { other != me }

    /// 2. Only an accepted request makes a friendship.
    public static func friendship(
        requester: SocialProfile.ID, recipient: SocialProfile.ID, accepted: Bool
    ) -> FriendPair? {
        accepted ? FriendPair(requester, recipient) : nil
    }

    /// 3 and 4. A refused request stays "sent" for its author, who cannot send it again.
    public static func requestOutcome(
        from: SocialProfile.ID, to: SocialProfile.ID, pending: Set<Edge>, declined: Set<Edge>
    ) -> RequestOutcome {
        let edge = Edge(from: from, to: to)
        if pending.contains(Edge(from: to, to: from)) { return .becomesFriendship }
        return pending.contains(edge) || declined.contains(edge) ? .alreadyPending : .created
    }

    /// 1 and 4. What `me` reads about `other`; a request `other` sent and `me` refused reads `none`.
    public static func relation(
        of other: SocialProfile.ID, me: SocialProfile.ID, friends: Set<FriendPair>,
        pending: Set<Edge>, declined: Set<Edge>
    ) -> Relation {
        if other == me { return .me }
        if let pair = FriendPair(me, other), friends.contains(pair) { return .friend }
        let sent = Edge(from: me, to: other)
        if pending.contains(sent) || declined.contains(sent) { return .requestSent }
        return pending.contains(Edge(from: other, to: me)) ? .requestReceived : .none
    }

    /// 5 and 10. Only friends are named, never me or a blocked person; everyone going counts.
    public static func participants(
        going: Set<SocialProfile.ID>, friends: Set<SocialProfile.ID>, blocked: Set<SocialProfile.ID>,
        me: SocialProfile.ID, otherCount: Int
    ) -> (namedFriends: Set<SocialProfile.ID>, total: Int) {
        (going.intersection(friends).subtracting(blocked).subtracting([me]), going.count + otherCount)
    }

    /// 6. Why `from` cannot invite `to` to `festival`, or nil. An invitee who already goes has no
    /// error of their own in `SocialError`: it reads `alreadyInvited`.
    public static func inviteRefusal( // swiftlint:disable:this function_parameter_count
        from: SocialProfile.ID, to: SocialProfile.ID, festival: Festival, now: Date,
        friends: Set<FriendPair>, going: [SocialProfile.ID: Set<Festival.ID>], previous: [Invitation]
    ) -> SocialError? {
        guard let pair = FriendPair(from, to), friends.contains(pair) else { return .notFriends }
        guard going[from]?.contains(festival.id) == true else { return .notGoing }
        guard festival.endDate >= now else { return .festivalEnded }
        if going[to]?.contains(festival.id) == true { return .alreadyInvited }
        let asked = previous.contains { $0.from.id == from && $0.to.id == to && $0.festivalId == festival.id }
        return asked ? .alreadyInvited : nil
    }

    /// 7. Saying "going" accepts the pending invitations I received for that festival.
    public static func invitationsAccepted(
        whenGoingTo festival: Festival.ID, me: SocialProfile.ID, in invitations: [Invitation]
    ) -> [Invitation.ID] {
        invitations.filter { $0.status == .pending && $0.festivalId == festival && $0.to.id == me }.map(\.id)
    }

    /// 9. No longer going cancels the pending invitations I sent for that festival.
    public static func invitationsCancelled(
        whenNoLongerGoingTo festival: Festival.ID, me: SocialProfile.ID, in invitations: [Invitation]
    ) -> [Invitation.ID] {
        invitations.filter { $0.status == .pending && $0.festivalId == festival && $0.from.id == me }.map(\.id)
    }

    /// 9. Removing a friend cancels the pending invitations between the two.
    public static func invitationsCancelled(
        whenRemovingFriend friend: SocialProfile.ID, me: SocialProfile.ID, in invitations: [Invitation]
    ) -> [Invitation.ID] {
        pendingBetween(friend, me, in: invitations)
    }

    /// 10. Blocking ends the friendship and drops the requests and pending invitations between the two.
    public static func blocking(
        _ other: SocialProfile.ID, me: SocialProfile.ID, friends: Set<FriendPair>, pending: Set<Edge>,
        in invitations: [Invitation]
        // swiftlint:disable:next large_tuple
    ) -> (endsFriendship: Bool, requestsDropped: Set<Edge>, invitationsDropped: [Invitation.ID]) {
        let ends = FriendPair(me, other).map(friends.contains) ?? false
        let dropped = pending.filter { Set([$0.from, $0.to]) == [me, other] }
        return (ends, dropped, pendingBetween(other, me, in: invitations))
    }

    /// 10. A block is kept on one side and hides both ways.
    public static func isHidden(_ a: SocialProfile.ID, _ b: SocialProfile.ID, blocks: Set<Edge>) -> Bool {
        blocks.contains(Edge(from: a, to: b)) || blocks.contains(Edge(from: b, to: a))
    }

    /// 11. Unique without regard to case (`Pseudo` already folds it); reserved pseudos are refused.
    public static func pseudoRefusal(_ pseudo: Pseudo, taken: Set<Pseudo>) -> SocialError? {
        if taken.contains(pseudo) { return .pseudoTaken }
        return reservedPseudos.contains(pseudo.value) ? .invalidPseudo : nil
    }

    private static func pendingBetween(
        _ a: SocialProfile.ID, _ b: SocialProfile.ID, in invitations: [Invitation]
    ) -> [Invitation.ID] {
        invitations.filter { $0.status == .pending && Set([$0.from.id, $0.to.id]) == [a, b] }.map(\.id)
    }
}
