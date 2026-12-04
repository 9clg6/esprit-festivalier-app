import EFDomain
import Foundation

extension MockSocialService {
    public func me() async throws -> MyProfile? {
        try await withAccount(needsProfile: false) { account, _ in try account.profile == nil ? nil : account.mine() }
    }

    /// The first save gives the scenario (3 friends, 1 request and 1 invitation received); later saves only rename.
    public func saveProfile(pseudo: Pseudo, displayName: String) async throws -> MyProfile {
        try await withAccount(needsProfile: false) { account, date in
            if let refusal = SocialRules.pseudoRefusal(pseudo, taken: Set(DemoPerson.all.map(\.pseudo))) {
                throw refusal
            }
            if account.profile == nil {
                account.friends = DemoPerson.scenarioFriends.map { .init(id: $0, since: date) }
                account.received = DemoPerson.with(id: DemoPerson.scenarioAsker).map {
                    [FriendRequest(id: "request-\($0.id)", from: $0.profile, via: .link, sentAt: date)]
                } ?? []
            }
            let me = SocialProfile(id: account.userId, pseudo: pseudo, displayName: displayName)
            if account.profile == nil { account.invitations = DemoPerson.scenarioInvitation(to: me, at: date) }
            account.profile = me
            return try account.mine()
        }
    }

    public func setFindableByPseudo(_ findable: Bool) async throws -> MyProfile {
        try await withAccount { account, _ in
            account.findableByPseudo = findable
            return try account.mine()
        }
    }

    public func resetFriendCode() async throws -> MyProfile {
        try await withAccount { account, _ in
            account.codeResets += 1
            return try account.mine()
        }
    }

    /// ponytail: no SMS is sent; the demo code works for any number.
    public func sendPhoneCode(to phone: PhoneNumber) async throws {
        try await withAccount { _, _ in }
    }

    public func verifyPhone(_ phone: PhoneNumber, code: String) async throws -> MyProfile {
        try await withAccount { account, _ in
            guard code == MockAuthService.demoCode else { throw SocialError.wrongCode }
            account.hasVerifiedPhone = true
            return try account.mine()
        }
    }

    public func removePhone() async throws -> MyProfile {
        try await withAccount { account, _ in
            account.hasVerifiedPhone = false
            return try account.mine()
        }
    }
}

extension SocialAccount {
    func mine() throws -> MyProfile {
        guard let profile else { throw SocialError.noProfile }
        return MyProfile(
            profile: profile, friendCode: friendCode, findableByPseudo: findableByPseudo,
            hasVerifiedPhone: hasVerifiedPhone)
    }
}
