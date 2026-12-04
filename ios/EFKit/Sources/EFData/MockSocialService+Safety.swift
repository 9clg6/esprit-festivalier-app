import EFDomain
import Foundation

extension MockSocialService {
    public func blocked() async throws -> [SocialProfile] {
        try await withAccount { account, _ in account.blocked.compactMap { DemoPerson.with(id: $0)?.profile } }
    }

    /// Rule 10: blocking ends the friendship and drops the requests between the two. Unblocking
    /// brings nothing back.
    public func setBlocked(_ blocked: Bool, _ id: SocialProfile.ID) async throws {
        try await withAccount { account, _ in
            guard !blocked else {
                guard DemoPerson.with(id: id) != nil else {
                    throw SocialError.unknownCode
                }
                let result = SocialRules.blocking(
                    id, me: account.userId, friends: account.pairs, pending: account.pendingEdges,
                    in: account.invitations)
                account.drop(result.invitationsDropped)
                if result.endsFriendship { account.friends.removeAll { $0.id == id } }
                account.sent.removeAll { result.requestsDropped.contains(.init(from: account.userId, to: $0.to)) }
                account.received.removeAll {
                    result.requestsDropped.contains(.init(from: $0.from.id, to: account.userId))
                }
                if !account.blocked.contains(id) { account.blocked.append(id) }
                return
            }
            account.blocked.removeAll { $0 == id }
        }
    }

    /// Kept in `social.json`, never sent (ADR-008 §5).
    public func report(_ id: SocialProfile.ID, reason: ReportReason) async throws {
        try await withAccount { account, date in account.reports.append(.init(id: id, reason: reason, date: date)) }
    }
}
