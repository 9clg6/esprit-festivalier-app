import Foundation

/// The signed-in account (FR-007). Apple accounts carry no e-mail.
public struct AuthSession: Sendable, Codable, Hashable {
    public enum Provider: String, Codable, Sendable { case apple, email }

    public let userId: String
    public let provider: Provider
    public let email: String?
    public let createdAt: Date
    /// Apple's stable user identifier, kept to ask Apple whether the credential is still valid.
    public let appleUserID: String?

    public init(userId: String, provider: Provider, email: String?, createdAt: Date, appleUserID: String? = nil) {
        self.userId = userId
        self.provider = provider
        self.email = email
        self.createdAt = createdAt
        self.appleUserID = appleUserID
    }
}

public enum AuthError: Error, Equatable {
    case invalidAppleToken, invalidEmail, wrongCode
}

/// What Sign in with Apple hands over, as Better Auth's Apple sign-in needs it (STORY-021): the
/// identity token, the raw nonce whose SHA-256 went in the request, and the one-time code.
public struct AppleCredential: Sendable, Hashable {
    public let idToken: String
    public let nonce: String
    public let authorizationCode: String?
    /// `ASAuthorizationAppleIDCredential.user`.
    public let userID: String?

    public init(idToken: String, nonce: String, authorizationCode: String?, userID: String? = nil) {
        self.idToken = idToken
        self.nonce = nonce
        self.authorizationCode = authorizationCode
        self.userID = userID
    }
}

public enum AppleCredentialState: Sendable, Equatable { case authorized, revoked, notFound, transferred }

/// The app target wraps `ASAuthorizationAppleIDProvider.credentialState(forUserID:)`.
public protocol AppleCredentialStateProvider: Sendable {
    func credentialState(forUserID: String) async -> AppleCredentialState
}

public enum AppleCredentialCheck {
    /// True when an Apple session's credential was revoked or is unknown to Apple (STORY-100).
    public static func shouldSignOut(session: AuthSession?, provider: some AppleCredentialStateProvider) async -> Bool {
        guard let session, session.provider == .apple, let id = session.appleUserID else { return false }
        let state = await provider.credentialState(forUserID: id)
        return state == .revoked || state == .notFound
    }
}

/// Sign in with Apple or an e-mail code (UX P6). The screens only know this protocol (NFR-008).
public protocol AuthService: Sendable {
    var session: AuthSession? { get async }
    func signInWithApple(_ credential: AppleCredential) async throws -> AuthSession
    func sendEmailCode(to email: String) async throws
    func verifyEmailCode(_ code: String, email: String) async throws -> AuthSession
    func signOut() async throws
    /// Clears the account and the personal data kept on the device.
    func deleteAccount() async throws
}

public enum SyncStatus: Sendable, Equatable {
    case unavailable
    // swiftlint:disable:next identifier_name
    case synced(at: Date)
}

/// Favorites, picks and preferences across devices (STORY-023).
public protocol SyncService: Sendable {
    /// nil: not synced yet.
    var lastSyncedAt: Date? { get async }
    func sync() async throws -> SyncStatus
}
