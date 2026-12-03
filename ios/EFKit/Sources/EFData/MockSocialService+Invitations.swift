import EFDomain
import Foundation

extension Invitation {
    func with(status: Status) -> Invitation {
        Invitation(id: id, festivalId: festivalId, from: from, to: to, sentAt: sentAt, status: status)
    }
}

extension DemoPerson {
    /// The scenario of a new profile: one invitation from a friend to a festival I do not go to.
    static func scenarioInvitation(to me: SocialProfile, at date: Date) -> [Invitation] {
        guard let inviter = with(id: scenarioInviter), let festival = inviter.festivals.first else { return [] }
        return [Invitation(
            id: "invitation-\(inviter.id)-\(festival)", festivalId: festival, from: inviter.profile, to: me,
            sentAt: date, status: .pending)]
    }
}

extension SocialAccount {
    mutating func drop(_ ids: [Invitation.ID]) { invitations.removeAll { ids.contains($0.id) } }

    mutating func mark(_ ids: [Invitation.ID], _ status: Invitation.Status) {
        invitations = invitations.map { ids.contains($0.id) ? $0.with(status: status) : $0 }
    }

    /// Rules 7 and 9: going accepts what I received for that festival, no longer going cancels what I sent.
    mutating func goingChanged(_ going: Bool, festival: Festival.ID) {
        if going {
            mark(SocialRules.invitationsAccepted(whenGoingTo: festival, me: userId, in: invitations), .accepted)
        } else {
            drop(SocialRules.invitationsCancelled(whenNoLongerGoingTo: festival, me: userId, in: invitations))
        }
    }

    /// A friend who accepts invitations says "going" once `answerDelay` has passed, read on the clock.
    mutating func settleInvitations(at now: Date, answerDelay: TimeInterval) {
        let due = invitations.filter {
            $0.status == .pending && $0.from.id == userId && $0.sentAt.addingTimeInterval(answerDelay) <= now
                && DemoPerson.with(id: $0.to.id)?.acceptsInvitations == true
        }
        mark(due.map(\.id), .accepted)
    }
}

extension MockSocialService {
    public func invitations() async throws -> (received: [Invitation], sent: [Invitation]) {
        try await withAccount { account, _ in
            // FR-044: hiding the invitations of ended festivals is not in STORY-070.
            (account.invitations.filter { $0.to.id == account.userId },
             account.invitations.filter { $0.from.id == account.userId })
        }
    }

    /// All or nothing: one refusal and no invitation is sent.
    public func invite(_ friends: [SocialProfile.ID], to festival: Festival.ID) async throws {
        let catalog = try await MockFestivalSource().festivals(updatedSince: nil)
        guard let target = catalog.first(where: { $0.id == festival }) else { throw SocialError.unknownCode }
        let mine = Set(await going().filter { !$0.deleted }.map(\.festivalId))
        try await withAccount { account, date in
            var seen = Set<SocialProfile.ID>()
            let ids = friends.filter { seen.insert($0).inserted }
            let going = Dictionary(
                uniqueKeysWithValues: DemoPerson.all.map { ($0.id, Set($0.festivals)) }
            ).merging([account.userId: mine]) { _, new in new }
            for id in ids {
                if let refusal = SocialRules.inviteRefusal(
                    from: account.userId, to: id, festival: target, now: date, friends: account.pairs,
                    going: going, previous: account.invitations) {
                    throw refusal
                }
            }
            guard let me = account.profile else { throw SocialError.noProfile }
            account.invitations += ids.compactMap { id in
                DemoPerson.with(id: id).map {
                    Invitation(
                        id: "invitation-\(me.id)-\(id)-\(festival)", festivalId: festival, from: me,
                        to: $0.profile, sentAt: date, status: .pending)
                }
            }
        }
    }

    /// "J'y vais !" is `setGoing(true)`, which accepts it (rule 7); "Pas cette fois" is silent.
    public func answer(invitation id: Invitation.ID, going: Bool) async throws {
        let invitation = try await withAccount { account, _ in
            guard let found = account.invitations.first(where: { $0.id == id && $0.to.id == account.userId })
            else { throw SocialError.unknownCode }
            if !going { account.mark([id], .declined) }
            return found
        }
        if going { try await setGoing(true, festival: invitation.festivalId) }
    }
}
