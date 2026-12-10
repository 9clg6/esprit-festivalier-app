import Foundation
import Testing
import EFDomain

// STORY-100: "À l'ouverture, getCredentialState : identifiant Apple révoqué → déconnexion locale".
// Assumed API (EFDomain):
// - enum AppleCredentialState: Sendable, Equatable { authorized, revoked, notFound, transferred }
// - protocol AppleCredentialStateProvider: Sendable { func credentialState(forUserID: String) async -> AppleCredentialState }
//   (the app target wraps ASAuthorizationAppleIDProvider.getCredentialState)
// - enum AppleCredentialCheck { static func shouldSignOut(session: AuthSession?, provider: some AppleCredentialStateProvider) async -> Bool }
//   true only for an Apple session with a stored Apple user id whose state is .revoked or .notFound;
//   the provider is not asked for any other session.
// - AuthSession.appleUserID: String? (init(userId:provider:email:createdAt:appleUserID: = nil))

private actor FakeProvider: AppleCredentialStateProvider {
    let state: AppleCredentialState
    private(set) var asked: [String] = []
    init(_ state: AppleCredentialState) { self.state = state }
    func credentialState(forUserID userID: String) -> AppleCredentialState {
        asked.append(userID)
        return state
    }
}

private let date = Date(timeIntervalSince1970: 1_795_000_000)
private let apple = AuthSession(userId: "apple-1", provider: .apple, email: nil, createdAt: date, appleUserID: "001234.abcd")

@Suite struct AppleCredentialCheckTests {
    @Test func aRevokedAppleIdSignsOut() async {
        let provider = FakeProvider(.revoked)
        #expect(await AppleCredentialCheck.shouldSignOut(session: apple, provider: provider))
        #expect(await provider.asked == ["001234.abcd"])
    }

    @Test func anUnknownAppleIdSignsOut() async {
        #expect(await AppleCredentialCheck.shouldSignOut(session: apple, provider: FakeProvider(.notFound)))
    }

    @Test func anAuthorizedAppleIdStaysSignedIn() async {
        #expect(await !AppleCredentialCheck.shouldSignOut(session: apple, provider: FakeProvider(.authorized)))
    }

    @Test func aTransferredAppleIdStaysSignedIn() async {
        #expect(await !AppleCredentialCheck.shouldSignOut(session: apple, provider: FakeProvider(.transferred)))
    }

    @Test func anEmailSessionIsNeverChecked() async {
        let email = AuthSession(userId: "email-1", provider: .email, email: "a@b.fr", createdAt: date)
        let provider = FakeProvider(.revoked)
        #expect(await !AppleCredentialCheck.shouldSignOut(session: email, provider: provider))
        #expect(await provider.asked.isEmpty)
    }

    @Test func anAppleSessionWithoutStoredIdIsNotChecked() async {
        let old = AuthSession(userId: "apple-1", provider: .apple, email: nil, createdAt: date)
        let provider = FakeProvider(.revoked)
        #expect(await !AppleCredentialCheck.shouldSignOut(session: old, provider: provider))
        #expect(await provider.asked.isEmpty)
    }

    @Test func noSessionMeansNothingToDo() async {
        let provider = FakeProvider(.revoked)
        #expect(await !AppleCredentialCheck.shouldSignOut(session: nil, provider: provider))
        #expect(await provider.asked.isEmpty)
    }
}
