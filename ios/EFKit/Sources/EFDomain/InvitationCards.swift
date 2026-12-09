import Foundation

/// What E9 (`InvitationCard`) and the E5 banner show for one festival: who invites me there (FR-044).
public struct InvitationCardContent: Sendable, Equatable, Identifiable {
    public let festival: Festival
    /// Earliest invitation first, once each.
    public let inviters: [SocialProfile]
    /// Every pending invitation the card stands for.
    public let invitationIDs: [Invitation.ID]
    public var id: Festival.ID { festival.id }

    public init(festival: Festival, inviters: [SocialProfile], invitationIDs: [Invitation.ID]) {
        self.festival = festival
        self.inviters = inviters
        self.invitationIDs = invitationIDs
    }
}

public enum InvitationCards {
    /// Pending invitations only, one card per festival of `festivals` not over at `now`; cards by festival start,
    /// then name. An invitation to a festival missing from `festivals` is dropped (nothing to show).
    public static func cards(from received: [Invitation], festivals: [Festival], now: Date) -> [InvitationCardContent] {
        let pending = received.filter { $0.status == .pending }.sorted { $0.sentAt < $1.sentAt }
        return festivals.filter { $0.endDate >= now }
            .sorted { ($0.startDate, $0.name) < ($1.startDate, $1.name) }
            .compactMap { festival in
                let invitations = pending.filter { $0.festivalId == festival.id }
                guard !invitations.isEmpty else { return nil }
                var seen = Set<SocialProfile.ID>()
                return InvitationCardContent(
                    festival: festival, inviters: invitations.map(\.from).filter { seen.insert($0.id).inserted },
                    invitationIDs: invitations.map(\.id))
            }
    }
}
