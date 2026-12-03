import EFDomain
import Foundation

/// The social service before the server (STORY-068, ADR-008 §5). Only "J'y vais !" and the
/// participants behave for real; the rest comes with STORY-069 and STORY-070.
/// `going.json` has the shape of `favorites.json`; it is kept without any account (FR-037).
public actor MockSocialService: SocialService {
    private var file: LocalJSONFile<GoingEntry>
    private let now: @Sendable () -> Date
    private var entries: [GoingEntry]

    /// `auth` and `answerDelay` are for the friends and invitations of STORY-069 and STORY-070.
    public init(
        directory: URL, auth: any AuthService, now: @escaping @Sendable () -> Date = { Date() },
        answerDelay: TimeInterval = 30
    ) {
        var file = LocalJSONFile<GoingEntry>(directory.appending(path: "going.json"))
        entries = file.read()
        self.file = file
        self.now = now
    }

    /// Reads the file again, after something else changed it (the account deletion erases it).
    public func reload() { entries = file.read() }

    /// Forgets what is in memory, before the account deletion erases the file.
    public func reset() { entries = [] }

    public func going() -> [GoingEntry] { entries }

    /// Idempotent: the same value twice keeps the entry and its date.
    public func setGoing(_ going: Bool, festival: Festival.ID) throws {
        let current = entries.first { $0.festivalId == festival }
        guard going != isGoing(festival), going || current != nil else { return }
        let updated = GoingEntry(festivalId: festival, updatedAt: now(), deleted: !going)
        let others = entries.filter { $0.festivalId != festival }
        try file.write(others + [updated], now: now())
        entries = others + [updated]
    }

    /// No friends yet (STORY-069), so no name. The total is made up from the festival id alone:
    /// no clock, no random, no `hashValue` (seeded per launch), plus me when I go.
    public func participants(of festival: Festival.ID) -> Participants {
        let seed = festival.unicodeScalars.reduce(UInt64(5381)) { $0 &* 33 &+ UInt64($1.value) }
        let others = 200 + Int(seed % 1800)
        return Participants(friends: [], total: others + (isGoing(festival) ? 1 : 0), isDemo: true)
    }

    private func isGoing(_ festival: Festival.ID) -> Bool {
        entries.contains { $0.festivalId == festival && !$0.deleted }
    }

    // MARK: Not in this story

    private struct NotInThisStory: Error {}

    public func me() async throws -> MyProfile? { throw NotInThisStory() } // STORY-069
    public func saveProfile(pseudo: Pseudo, displayName: String) async throws -> MyProfile {
        throw NotInThisStory() // STORY-069
    }
    public func setFindableByPseudo(_ findable: Bool) async throws -> MyProfile { throw NotInThisStory() } // STORY-069
    public func resetFriendCode() async throws -> MyProfile { throw NotInThisStory() } // STORY-069
    public func sendPhoneCode(to phone: PhoneNumber) async throws { throw NotInThisStory() } // STORY-069
    public func verifyPhone(_ phone: PhoneNumber, code: String) async throws -> MyProfile {
        throw NotInThisStory() // STORY-069
    }
    public func removePhone() async throws -> MyProfile { throw NotInThisStory() } // STORY-069
    public func friends() async throws -> [Friend] { [] } // STORY-069
    public func requests() async throws -> (received: [FriendRequest], sent: [Person]) { ([], []) } // STORY-069
    public func search(pseudoPrefix: String) async throws -> [Person] { [] } // STORY-069
    public func person(code: String) async throws -> Person { throw NotInThisStory() } // STORY-069
    public func requestFriend(_ target: FriendTarget) async throws { throw NotInThisStory() } // STORY-069
    public func answer(request id: FriendRequest.ID, accept: Bool) async throws { throw NotInThisStory() } // STORY-069
    public func cancelRequest(to id: SocialProfile.ID) async throws { throw NotInThisStory() } // STORY-069
    public func removeFriend(_ id: SocialProfile.ID) async throws { throw NotInThisStory() } // STORY-069
    public func festivals(of friend: SocialProfile.ID) async throws -> [Festival.ID] { [] } // STORY-069
    public func invitations() async throws -> (received: [Invitation], sent: [Invitation]) { ([], []) } // STORY-070
    public func invite(_ friends: [SocialProfile.ID], to festival: Festival.ID) async throws {
        throw NotInThisStory() // STORY-070
    }
    public func answer(invitation id: Invitation.ID, going: Bool) async throws { throw NotInThisStory() } // STORY-070
    public func blocked() async throws -> [SocialProfile] { [] } // STORY-070
    public func setBlocked(_ blocked: Bool, _ id: SocialProfile.ID) async throws { throw NotInThisStory() } // STORY-070
    public func report(_ id: SocialProfile.ID, reason: ReportReason) async throws {
        throw NotInThisStory() // STORY-070
    }
    public func events() async throws -> [SocialEvent] { [] } // STORY-070
}
