import EFDomain
import Foundation

extension SocialAccount {
    var pairs: Set<FriendPair> { Set(friends.compactMap { FriendPair(userId, $0.id) }) }

    var pendingEdges: Set<SocialRules.Edge> {
        Set(sent.map { .init(from: userId, to: $0.to) } + received.map { .init(from: $0.from.id, to: userId) })
    }

    func relation(of other: SocialProfile.ID) -> Relation {
        SocialRules.relation(of: other, me: userId, friends: pairs, pending: pendingEdges, declined: [])
    }

    func hides(_ other: SocialProfile.ID) -> Bool {
        SocialRules.isHidden(userId, other, blocks: Set(blocked.map { .init(from: userId, to: $0) }))
    }

    func person(_ demo: DemoPerson) -> Person { Person(profile: demo.profile, relation: relation(of: demo.id)) }

    /// The simulated people answer once `answerDelay` has passed: those who accept become friends
    /// (since the moment they answered), the others leave the request "sent" for ever.
    mutating func settle(at now: Date, answerDelay: TimeInterval) {
        for request in sent where request.sentAt.addingTimeInterval(answerDelay) <= now {
            guard DemoPerson.with(id: request.to)?.acceptsRequests == true else { continue }
            sent.removeAll { $0.to == request.to }
            friends.append(.init(id: request.to, since: request.sentAt.addingTimeInterval(answerDelay)))
            acceptedRequests.append(request.to)
        }
        settleInvitations(at: now, answerDelay: answerDelay)
    }
}

extension MockSocialService {
    public func friends() async throws -> [Friend] {
        try await withAccount { account, _ in
            account.friends.compactMap { record in
                DemoPerson.with(id: record.id).map { Friend(profile: $0.profile, since: record.since) }
            }
        }
    }

    public func requests() async throws -> (received: [FriendRequest], sent: [Person]) {
        try await withAccount { account, _ in
            (account.received, account.sent.compactMap { DemoPerson.with(id: $0.to).map(account.person) })
        }
    }

    /// 3 characters at least, 20 results at most, nobody blocked, not me.
    public func search(pseudoPrefix: String) async throws -> [Person] {
        try await withAccount { account, _ in
            let prefix = pseudoPrefix.lowercased()
            guard prefix.count >= 3 else { return [] }
            let found = DemoPerson.all.filter {
                $0.pseudo.value.hasPrefix(prefix) && $0.isFindableByPseudo && !account.hides($0.id)
            }
            return found.prefix(20).map(account.person)
        }
    }

    public func person(code: String) async throws -> Person {
        try await withAccount { account, _ in
            if code == account.friendCode, let profile = account.profile {
                return Person(profile: profile, relation: .me)
            }
            guard let demo = DemoPerson.all.first(where: { $0.friendCode == code && !account.hides($0.id) })
            else { throw SocialError.unknownCode }
            return account.person(demo)
        }
    }

    /// The people of `numbers` who chose to be found by number, not blocked. Nothing is stored.
    public func matchNumbers(_ numbers: [PhoneNumber]) async throws -> [Person] {
        let wanted = Set(numbers)
        return try await withAccount { account, _ in
            DemoPerson.all.filter { wanted.contains($0.phone) && $0.isFindableByPhone && !account.hides($0.id) }
                .map(account.person)
        }
    }

    /// A number gets the same silent answer whoever it belongs to (rule 13): unknown, hidden from numbers
    /// or blocked. A code or a pseudo that nobody has, that is not findable, mine or blocked, is `unknownCode`.
    public func requestFriend(_ target: FriendTarget) async throws {
        try await withAccount { account, date in
            let demo: DemoPerson?
            switch target {
            case .code(let code): demo = DemoPerson.all.first { $0.friendCode == code }
            case .pseudo(let pseudo): demo = DemoPerson.all.first { $0.pseudo == pseudo && $0.isFindableByPseudo }
            case .phone(let phone): demo = DemoPerson.all.first { $0.phone == phone && $0.isFindableByPhone }
            case .contact(let id): demo = DemoPerson.all.first { $0.id == id && $0.isFindableByPhone }
            }
            guard let demo, !account.hides(demo.id) else {
                if case .phone = target { return }
                throw SocialError.unknownCode
            }
            switch SocialRules.requestOutcome(
                from: account.userId, to: demo.id, pending: account.pendingEdges, declined: []
            ) {
            case .created where account.relation(of: demo.id) != .friend:
                account.sent.append(.init(to: demo.id, sentAt: date))
            case .becomesFriendship:
                account.received.removeAll { $0.from.id == demo.id }
                account.friends.append(.init(id: demo.id, since: date))
            default: break
            }
        }
    }

    public func answer(request id: FriendRequest.ID, accept: Bool) async throws {
        try await withAccount { account, date in
            guard let request = account.received.first(where: { $0.id == id }) else { throw SocialError.unknownCode }
            account.received.removeAll { $0.id == id }
            if SocialRules.friendship(requester: request.from.id, recipient: account.userId, accepted: accept) != nil {
                account.friends.append(.init(id: request.from.id, since: date))
            }
        }
    }

    public func cancelRequest(to id: SocialProfile.ID) async throws {
        try await withAccount { account, _ in account.sent.removeAll { $0.to == id } }
    }

    public func removeFriend(_ id: SocialProfile.ID) async throws {
        try await withAccount { account, _ in
            account.drop(SocialRules.invitationsCancelled(
                whenRemovingFriend: id, me: account.userId, in: account.invitations))
            account.friends.removeAll { $0.id == id }
        }
    }

    public func festivals(of friend: SocialProfile.ID) async throws -> [Festival.ID] {
        try await withAccount { account, _ in
            guard account.friends.contains(where: { $0.id == friend }) else { throw SocialError.notFriends }
            return DemoPerson.with(id: friend)?.festivals ?? []
        }
    }
}
