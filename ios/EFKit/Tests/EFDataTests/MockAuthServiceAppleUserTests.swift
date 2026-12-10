import Foundation
import Testing
import EFDomain
import EFData

// STORY-100: the Apple user identifier (ASAuthorizationAppleIDCredential.user) is kept with the session,
// so the next launch can ask getCredentialState. Helper `temporaryDirectory` in FavoritesStoreTests.swift.
// Assumed API: AppleCredential(idToken:nonce:authorizationCode:userID: String? = nil);
// AuthSession.appleUserID: String?, copied from the credential, nil for e-mail sessions.

@Suite struct MockAuthServiceAppleUserTests {
    @Test func theAppleUserIdIsKeptWithTheSession() async throws {
        let auth = MockAuthService(directory: temporaryDirectory())
        let session = try await auth.signInWithApple(
            AppleCredential(idToken: "t", nonce: "n", authorizationCode: nil, userID: "001234.abcd")
        )
        #expect(session.appleUserID == "001234.abcd")
        #expect(await auth.session?.appleUserID == "001234.abcd")
    }

    @Test func theAppleUserIdSurvivesARestart() async throws {
        let directory = temporaryDirectory()
        _ = try await MockAuthService(directory: directory).signInWithApple(
            AppleCredential(idToken: "t", nonce: "n", authorizationCode: nil, userID: "001234.abcd")
        )
        #expect(await MockAuthService(directory: directory).session?.appleUserID == "001234.abcd")
    }

    @Test func aCredentialWithoutUserIdGivesNone() async throws {
        let auth = MockAuthService(directory: temporaryDirectory())
        let session = try await auth.signInWithApple(AppleCredential(idToken: "t", nonce: "n", authorizationCode: nil))
        #expect(session.appleUserID == nil)
    }

    @Test func anEmailSessionHasNoAppleUserId() async throws {
        let auth = MockAuthService(directory: temporaryDirectory())
        let session = try await auth.verifyEmailCode(MockAuthService.demoCode, email: "fan@example.org")
        #expect(session.appleUserID == nil)
    }

    @Test func aSessionFileWrittenBeforeStillLoads() async throws {
        let directory = temporaryDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let old = #"{"userId":"apple-1","provider":"apple","createdAt":"2026-11-25T09:30:00Z"}"#
        try Data(old.utf8).write(to: directory.appending(path: "session.json"))
        let session = await MockAuthService(directory: directory).session
        #expect(session?.userId == "apple-1")
        #expect(session?.appleUserID == nil)
    }
}
