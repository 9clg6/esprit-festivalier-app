import EFDomain
import Foundation

/// The social service before the server (ADR-008 §5). "J'y vais !" (STORY-068) and the profile,
/// friends and safety (STORY-069, in the `MockSocialService+*` files) behave for real; the
/// invitations and events come with STORY-070.
/// `going.json` has the shape of `favorites.json`; it is kept without any account (FR-037).
/// `social.json` keeps one entry per account, so another account starts again from the scenario.
public actor MockSocialService: SocialService {
    private var file: LocalJSONFile<GoingEntry>
    private var socialFile: LocalJSONFile<SocialAccount>
    private let auth: any AuthService
    private let now: @Sendable () -> Date
    private let answerDelay: TimeInterval
    private var entries: [GoingEntry]
    private var accounts: [SocialAccount]

    /// `answerDelay`: how long a simulated person takes to answer a request, read on the injected clock.
    public init(
        directory: URL, auth: any AuthService, now: @escaping @Sendable () -> Date = { Date() },
        answerDelay: TimeInterval = 30
    ) {
        var file = LocalJSONFile<GoingEntry>(directory.appending(path: "going.json"))
        var socialFile = LocalJSONFile<SocialAccount>(directory.appending(path: "social.json"))
        entries = file.read()
        accounts = socialFile.read()
        self.file = file
        self.socialFile = socialFile
        self.auth = auth
        self.now = now
        self.answerDelay = answerDelay
    }

    /// Reads the files again, after something else changed them (the account deletion erases them).
    public func reload() {
        entries = file.read()
        accounts = socialFile.read()
    }

    /// Forgets what is in memory, before the account deletion erases the files.
    public func reset() {
        entries = []
        accounts = []
    }

    /// Runs `body` on the signed-in account, after the simulated answers due at `now()`, and keeps
    /// the result when it changed. Rule 12: `signedOut` without a session, `noProfile` without a profile.
    func withAccount<T>(
        needsProfile: Bool = true, _ body: (inout SocialAccount, Date) throws -> T
    ) async throws -> T {
        guard let userId = await auth.session?.userId else { throw SocialError.signedOut }
        let date = now()
        let index = accounts.firstIndex { $0.userId == userId }
        let saved = index.map { accounts[$0] } ?? SocialAccount(userId: userId)
        if needsProfile, saved.profile == nil { throw SocialError.noProfile }
        var account = saved
        account.settle(at: date, answerDelay: answerDelay)
        let result = try body(&account, date)
        if account != saved || index == nil {
            var updated = accounts
            if let index { updated[index] = account } else { updated.append(account) }
            try socialFile.write(updated, now: date)
            accounts = updated
        }
        return result
    }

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

    /// The total is made up from the festival id alone (no clock, no random, no `hashValue`), plus me
    /// when I go: it does not depend on my profile, the simulated friends who go are already in it.
    /// The names are my friends who go, never me or a blocked person (rules 5 and 10).
    public func participants(of festival: Festival.ID) async -> Participants {
        let others = 200 + Int(stableSeed(festival) % 1800)
        // ponytail: without session or profile there is no friend to name, whatever failed.
        let named = (try? await withAccount(needsProfile: false) { account, _ in
            SocialRules.participants(
                going: Set(DemoPerson.all.filter { $0.festivals.contains(festival) }.map(\.id)),
                friends: Set(account.friends.map(\.id)), blocked: Set(account.blocked), me: account.userId,
                otherCount: 0
            ).namedFriends
        }) ?? []
        let friends = DemoPerson.all.filter { named.contains($0.id) }.map(\.profile)
        return Participants(friends: friends, total: others + (isGoing(festival) ? 1 : 0), isDemo: true)
    }

    private func isGoing(_ festival: Festival.ID) -> Bool {
        entries.contains { $0.festivalId == festival && !$0.deleted }
    }

    // MARK: STORY-070

    private struct NotInThisStory: Error {}

    public func invitations() async throws -> (received: [Invitation], sent: [Invitation]) { ([], []) } // STORY-070
    public func invite(_ friends: [SocialProfile.ID], to festival: Festival.ID) async throws {
        throw NotInThisStory() // STORY-070
    }
    public func answer(invitation id: Invitation.ID, going: Bool) async throws { throw NotInThisStory() } // STORY-070
    public func events() async throws -> [SocialEvent] { [] } // STORY-070
}
