import Foundation
import Testing
import EFDomain
import EFData

// Shared helpers for the STORY-069 specs (mock social service: profile, friends, blocking).
// Need: docs/sprint-plan STORY-069, ADR-008 §3 (rules 1 to 4, 10 to 13), §5 and §10, PRD FR-038 to FR-042
// and FR-046. Everything goes through the public `SocialService` API; the only extra reads are
// `social-demo.json` (the 12 simulated people, to know who accepts) and, for reports, `social.json`.

let demoAnswerDelay: TimeInterval = 30

/// A clock moved by hand, to drive the simulated answers without sleeping.
final class HandClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current = Date(timeIntervalSince1970: 1_795_000_000)

    func now() -> Date { lock.withLock { current } }
    func advance(by seconds: TimeInterval) { lock.withLock { current += seconds } }
}

/// One simulated person, as `social-demo.json` states them.
struct DemoPerson: Decodable {
    let id: String
    let pseudo: String
    let displayName: String
    let friendCode: String
    let phone: String
    let festivals: [String]
    let acceptsRequests: Bool
    let acceptsInvitations: Bool

    var profileID: SocialProfile.ID { id }
}

func demoPeople() throws -> [DemoPerson] {
    let resource = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Sources/EFData/Resources/social-demo.json")
    return try JSONDecoder().decode([DemoPerson].self, from: Data(contentsOf: resource))
}

/// A device: the auth service, the manual clock and the social service built on both.
struct Device {
    let directory: URL
    let auth: MockAuthService
    let clock: HandClock
    let service: MockSocialService

    /// A new service on the same files, the same account (a relaunch).
    func relaunched() -> Device {
        Device(directory: directory, auth: auth, clock: clock, service: makeService(directory, auth, clock))
    }

    func signIn(as email: String) async throws {
        try await auth.signOut()
        _ = try await auth.verifyEmailCode(demoEmailCode, email: email)
    }
}

private func makeService(_ directory: URL, _ auth: MockAuthService, _ clock: HandClock) -> MockSocialService {
    MockSocialService(
        directory: directory, auth: auth, now: { clock.now() }, answerDelay: demoAnswerDelay)
}

/// Somebody signed in, no profile yet; simulated answers come after `demoAnswerDelay` seconds.
func signedInDevice() async throws -> Device {
    let directory = temporaryDirectory()
    let auth = try await signedInAuth(in: directory)
    let clock = HandClock()
    return Device(directory: directory, auth: auth, clock: clock, service: makeService(directory, auth, clock))
}

/// Nobody signed in.
func signedOutDevice() -> Device {
    let directory = temporaryDirectory()
    let auth = MockAuthService(directory: directory.appending(path: "auth"))
    let clock = HandClock()
    return Device(directory: directory, auth: auth, clock: clock, service: makeService(directory, auth, clock))
}

let myPseudo = "lea.demo"

func pseudo(_ text: String) throws -> Pseudo { try #require(Pseudo(text)) }

/// Signed in with a profile: the scenario of ADR-008 §5 is in place.
func deviceWithProfile() async throws -> (device: Device, me: MyProfile) {
    let device = try await signedInDevice()
    let me = try await device.service.saveProfile(pseudo: try pseudo(myPseudo), displayName: "Léa")
    return (device, me)
}

/// The simulated people who are neither my friend nor the author of the request I received.
func strangers(of device: Device) async throws -> [DemoPerson] {
    let friends = Set(try await device.service.friends().map(\.profile.id))
    let askers = Set(try await device.service.requests().received.map(\.from.id))
    return try demoPeople().filter { !friends.contains($0.id) && !askers.contains($0.id) }
}

func stranger(of device: Device, accepting: Bool) async throws -> DemoPerson {
    try #require(try await strangers(of: device).first { $0.acceptsRequests == accepting })
}

/// Moves the clock past the answer delay.
func letTheFriendsAnswer(_ device: Device) {
    device.clock.advance(by: demoAnswerDelay + 1)
}

func isFriend(_ id: SocialProfile.ID, on device: Device) async throws -> Bool {
    try await device.service.friends().contains { $0.profile.id == id }
}

func isRequested(_ id: SocialProfile.ID, on device: Device) async throws -> Bool {
    try await device.service.requests().sent.contains { $0.profile.id == id }
}

/// Resolves to the error a call throws, or nil when it does not throw.
func socialError(_ call: () async throws -> some Any) async -> SocialError? {
    do { _ = try await call() } catch { return error as? SocialError }
    return nil
}
