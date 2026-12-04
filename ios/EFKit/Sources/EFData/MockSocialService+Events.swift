import EFDomain
import Foundation

extension MockSocialService {
    /// The news of the four cases of FR-045, each one returned once (kept in `announced`). Never a
    /// refusal, a removal or a block: those leave nothing in the account to announce.
    public func events() async throws -> [SocialEvent] {
        try await withAccount { account, _ in
            let friends = Set(account.friends.map(\.id))
            let all: [(key: String, event: SocialEvent)] =
                account.invitations.filter { $0.to.id == account.userId && $0.status == .pending }
                    .map { ("invitation-\($0.id)", .invitationReceived($0)) }
                + account.received.map { ("request-\($0.id)", .friendRequestReceived($0)) }
                + account.acceptedRequests.filter { friends.contains($0) }.compactMap { id in
                    DemoPerson.with(id: id).map { ("accepted-\(id)", .friendRequestAccepted($0.profile)) }
                }
                + account.invitations.filter { $0.from.id == account.userId && $0.status == .accepted }
                    .map { ("answer-\($0.id)", .invitationAccepted(by: $0.to, festivalId: $0.festivalId)) }
            let fresh = all.filter { !account.announced.contains($0.key) }
            account.announced.formUnion(fresh.map(\.key))
            return fresh.map(\.event)
        }
    }
}
