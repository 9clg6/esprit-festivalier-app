import EFDomain
import Foundation

/// The `social` part of "Exporter mes données" (STORY-078, FR-047): what this device knows of the social data,
/// in the rows the document shows. Ids and the phone number are not exported (the number is never read back).
public struct SocialExport: Sendable, Codable, Equatable {
    private struct ProfileRow: Codable, Equatable {
        let pseudo: String
        let displayName: String
        let friendCode: String
        let findableByPseudo: Bool
        let hasVerifiedPhone: Bool
    }

    private struct GoingRow: Codable, Equatable {
        let festivalId: Festival.ID
        let goingAt: Date
    }

    private struct FriendRow: Codable, Equatable {
        let pseudo: String
        let displayName: String
        let since: Date
    }

    private struct PersonRow: Codable, Equatable {
        let pseudo: String
        let displayName: String
    }

    private struct ReceivedRow: Codable, Equatable {
        let pseudo: String
        let displayName: String
        let via: FriendRequest.Via
        let sentAt: Date
    }

    private struct RequestsRow: Codable, Equatable {
        let received: [ReceivedRow]
        let sent: [PersonRow]
    }

    private struct SentRow: Codable, Equatable {
        let festivalId: Festival.ID
        let to: String
        let sentAt: Date
        let status: Invitation.Status
    }

    private struct ReceivedInvitationRow: Codable, Equatable {
        let festivalId: Festival.ID
        let from: String
        let sentAt: Date
        let status: Invitation.Status
    }

    private struct InvitationsRow: Codable, Equatable {
        let received: [ReceivedInvitationRow]
        let sent: [SentRow]
    }

    private let profile: ProfileRow?
    private let going: [GoingRow]
    private let friends: [FriendRow]
    private let requests: RequestsRow
    private let invitations: InvitationsRow
    private let blocked: [PersonRow]

    /// `going` keeps live entries only, like the favorites.
    public init(
        profile: MyProfile? = nil, going: [GoingEntry] = [], friends: [Friend] = [],
        requestsReceived: [FriendRequest] = [], requestsSent: [Person] = [],
        invitationsReceived: [Invitation] = [], invitationsSent: [Invitation] = [], blocked: [SocialProfile] = []
    ) {
        self.profile = profile.map {
            ProfileRow(
                pseudo: $0.profile.pseudo.value, displayName: $0.profile.displayName, friendCode: $0.friendCode,
                findableByPseudo: $0.findableByPseudo, hasVerifiedPhone: $0.hasVerifiedPhone)
        }
        self.going = going.filter { !$0.deleted }.map { GoingRow(festivalId: $0.festivalId, goingAt: $0.updatedAt) }
        self.friends = friends.map {
            FriendRow(pseudo: $0.profile.pseudo.value, displayName: $0.profile.displayName, since: $0.since)
        }
        requests = RequestsRow(
            received: requestsReceived.map {
                ReceivedRow(
                    pseudo: $0.from.pseudo.value, displayName: $0.from.displayName, via: $0.via, sentAt: $0.sentAt)
            },
            sent: requestsSent.map { PersonRow(pseudo: $0.profile.pseudo.value, displayName: $0.profile.displayName) })
        self.invitations = InvitationsRow(
            received: invitationsReceived.map {
                ReceivedInvitationRow(
                    festivalId: $0.festivalId, from: $0.from.pseudo.value, sentAt: $0.sentAt, status: $0.status)
            },
            sent: invitationsSent.map {
                SentRow(festivalId: $0.festivalId, to: $0.to.pseudo.value, sentAt: $0.sentAt, status: $0.status)
            })
        self.blocked = blocked.map { PersonRow(pseudo: $0.pseudo.value, displayName: $0.displayName) }
    }

    private enum CodingKeys: String, CodingKey { case profile, going, friends, requests, invitations, blocked }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        profile = try container.decodeIfPresent(ProfileRow.self, forKey: .profile)
        going = try container.decode([GoingRow].self, forKey: .going)
        friends = try container.decode([FriendRow].self, forKey: .friends)
        requests = try container.decode(RequestsRow.self, forKey: .requests)
        invitations = try container.decode(InvitationsRow.self, forKey: .invitations)
        blocked = try container.decode([PersonRow].self, forKey: .blocked)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        // `null` without a profile: the key is always there.
        try container.encode(profile, forKey: .profile)
        try container.encode(going, forKey: .going)
        try container.encode(friends, forKey: .friends)
        try container.encode(requests, forKey: .requests)
        try container.encode(invitations, forKey: .invitations)
        try container.encode(blocked, forKey: .blocked)
    }
}

public extension SocialService {
    /// What this device knows of the social data of the signed-in account, plus "J'y vais !" (kept without an
    /// account). A part the service refuses (signed out, no profile, failure) is empty, never a throw.
    func socialExport() async -> SocialExport {
        let requests = try? await requests()
        let invitations = try? await invitations()
        return SocialExport(
            profile: (try? await me()) ?? nil, going: (try? await going()) ?? [],
            friends: (try? await friends()) ?? [], requestsReceived: requests?.received ?? [],
            requestsSent: requests?.sent ?? [], invitationsReceived: invitations?.received ?? [],
            invitationsSent: invitations?.sent ?? [], blocked: (try? await blocked()) ?? [])
    }
}
