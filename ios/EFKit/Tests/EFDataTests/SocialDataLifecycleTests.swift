import Foundation
import Testing
import EFDomain
import EFData

// STORY-078, FR-047, on the folder (the app's `Application Support/EspritFestivalier`, which holds `going.json`,
// `social.json` and, since STORY-077, `notified-social.json`; the session lives in its `Account` subfolder).
// 1. "Supprimer mon compte" erases `going.json`, `social.json` and `notified-social.json`: profile, "J'y vais !",
//    friendships, requests, invitations, blocks, and the memory of what was notified. Nothing comes back after
//    the service reads its files again (`reset()` before, `reload()` after: ADR-008 §5).
// 2. "Se déconnecter" keeps "J'y vais !" (on the device, like the favorites) and hides friends and invitations.
//    Signing in again gives the account back.
// Both are met by the code of STORY-068 to 077 (the deletion erases the whole folder): these specs pin them.

private let karim = SocialProfile(id: "karim", pseudo: Pseudo("karim.b")!, displayName: "Karim")

private struct AppFolder {
    let data: URL
    let auth: MockAuthService
    let service: MockSocialService
    let notifier: SocialNotifier

    func file(_ name: String) -> URL { data.appending(path: name) }
    func exists(_ name: String) -> Bool { FileManager.default.fileExists(atPath: file(name).path) }
}

/// Signed in with a profile, going to a festival, with one friend request sent and one news notified:
/// every social file exists.
private func appFolder() async throws -> AppFolder {
    let data = temporaryDirectory()
    let auth = MockAuthService(directory: data.appending(path: "Account"), userDataDirectories: [data])
    _ = try await auth.verifyEmailCode(demoEmailCode, email: "lea@example.org")
    let service = MockSocialService(directory: data, auth: auth, answerDelay: 0)
    let notifier = SocialNotifier(directory: data, events: { [.friendRequestAccepted(karim)] })
    _ = try await service.saveProfile(pseudo: try #require(Pseudo("lea.demo")), displayName: "Léa")
    try await service.setGoing(true, festival: "hellfest")
    _ = await notifier.pending(festivalNames: [:], preferences: .init())
    return AppFolder(data: data, auth: auth, service: service, notifier: notifier)
}

/// What `AccountModel.deleteAccount` does for the social files.
private func deleteAccount(_ app: AppFolder) async throws {
    await app.service.reset()
    try await app.auth.deleteAccount()
    await app.service.reload()
}

@Suite struct SocialDataLifecycleTests {
    // MARK: Deletion

    @Test func theFolderHoldsTheThreeSocialFilesBeforeTheDeletion() async throws {
        let app = try await appFolder()

        #expect(app.exists("going.json"))
        #expect(app.exists("social.json"))
        #expect(app.exists("notified-social.json"))
    }

    @Test func deletingTheAccountErasesGoingSocialAndNotifiedFiles() async throws {
        let app = try await appFolder()

        try await deleteAccount(app)

        #expect(!app.exists("going.json"))
        #expect(!app.exists("social.json"))
        #expect(!app.exists("notified-social.json"))
    }

    @Test func afterTheDeletionNothingSocialIsLeftInTheService() async throws {
        let app = try await appFolder()

        try await deleteAccount(app)

        #expect(try await app.service.going().isEmpty)
        #expect(await app.auth.session == nil)
    }

    @Test func afterTheDeletionTheSameAccountStartsFromNothing() async throws {
        let app = try await appFolder()
        try await deleteAccount(app)

        _ = try await app.auth.verifyEmailCode(demoEmailCode, email: "lea@example.org")

        #expect(try await app.service.me() == nil, "no profile")
        #expect(try await app.service.going().isEmpty, "no J'y vais")
        #expect(await socialError { try await app.service.friends() } == .noProfile)
    }

    @Test func afterTheDeletionTheNewsOfBeforeCanBeNotifiedAgain() async throws {
        let app = try await appFolder()

        try await deleteAccount(app)

        let again = SocialNotifier(directory: app.data, events: { [.friendRequestAccepted(karim)] })
        #expect(await again.pending(festivalNames: [:], preferences: .init()).count == 1)
    }

    @Test func deletingTheAccountKeepsNothingOfTheSocialFilesInTheFolder() async throws {
        let app = try await appFolder()

        try await deleteAccount(app)

        let left = (try? FileManager.default.contentsOfDirectory(atPath: app.data.path)) ?? []
        #expect(left.filter { $0.hasSuffix(".json") }.isEmpty, "left: \(left)")
    }

    // MARK: Signing out

    @Test func signingOutKeepsMyGoingOnTheDevice() async throws {
        let app = try await appFolder()

        try await app.auth.signOut()

        #expect(try await app.service.going().map(\.festivalId) == ["hellfest"])
        #expect(app.exists("going.json"))
    }

    @Test func signingOutKeepsMyGoingAfterARelaunch() async throws {
        let app = try await appFolder()
        try await app.auth.signOut()

        let relaunched = MockSocialService(directory: app.data, auth: app.auth, answerDelay: 0)

        #expect(try await relaunched.going().map(\.festivalId) == ["hellfest"])
    }

    @Test func signingOutHidesFriendsRequestsInvitationsAndBlocks() async throws {
        let app = try await appFolder()

        try await app.auth.signOut()

        #expect(await socialError { try await app.service.friends() } == .signedOut)
        #expect(await socialError { try await app.service.requests() } == .signedOut)
        #expect(await socialError { try await app.service.invitations() } == .signedOut)
        #expect(await socialError { try await app.service.blocked() } == .signedOut)
    }

    @Test func signingOutNamesNoFriendAmongTheParticipants() async throws {
        let app = try await appFolder()
        // Léa (a scenario friend) goes to hellfest: named while signed in.
        #expect(try await app.service.participants(of: "hellfest").friends.isEmpty == false)

        try await app.auth.signOut()

        #expect(try await app.service.participants(of: "hellfest").friends.isEmpty)
    }

    @Test func signingOutKeepsTheSocialFileForTheNextSignIn() async throws {
        let app = try await appFolder()

        try await app.auth.signOut()

        #expect(app.exists("social.json"))
        _ = try await app.auth.verifyEmailCode(demoEmailCode, email: "lea@example.org")
        #expect(try await app.service.friends().count == 3)
        #expect(try await app.service.going().map(\.festivalId) == ["hellfest"])
    }

    @Test func theExportAfterSigningOutKeepsMyGoingAndHidesTheRest() async throws {
        let app = try await appFolder()
        try await app.auth.signOut()

        let export = await app.service.socialExport()

        #expect(export == SocialExport(going: [try #require(try await app.service.going().first)]))
    }
}
