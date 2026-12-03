import Foundation
import EFDomain
import EFData

// Shared helpers for the STORY-068 specs (mock social service: "J'y vais !" and participants).
// Need: docs/sprint-plan STORY-068, ADR-008 §3 (rules 5, 8, 12) and §5, PRD FR-037 and FR-043.
// Missing symbol the specs are written against (nothing else):
//   EFData: actor MockSocialService: SocialService
//     init(directory: URL, auth: any AuthService, now: @escaping @Sendable () -> Date = { Date() },
//          answerDelay: TimeInterval = 30)
//     func reset()    // forgets what is in memory, before the account deletion erases the files
//     func reload()   // reads the files again, after the erasure (same pair as LocalReactionService)
// Not tested here, on purpose: ADR-008 rule 8 ("J'y vais !" adds the favorite). The ADR (§3 rule 8
// and §6) gives it to `SocialModel` in the app, with `FavoritesModel`, not to the service; it is
// specified with STORY-071.

let demoEmailCode = "000000"

func makeSocial(
    in directory: URL, auth: (any AuthService)? = nil, clock: SteppingClock = SteppingClock()
) -> MockSocialService {
    MockSocialService(
        directory: directory,
        auth: auth ?? MockAuthService(directory: directory.appending(path: "auth")),
        now: { clock.now() }, answerDelay: 0)
}

/// An auth service with somebody signed in (the account the social profile will belong to).
func signedInAuth(in directory: URL) async throws -> MockAuthService {
    let auth = MockAuthService(directory: directory.appending(path: "auth"))
    _ = try await auth.verifyEmailCode(demoEmailCode, email: "lea@example.org")
    return auth
}

func demoFestivalIDs() async throws -> [Festival.ID] {
    try await MockFestivalSource().festivals(updatedSince: nil).map(\.id)
}

func goingFile(in directory: URL) -> URL { directory.appending(path: "going.json") }
