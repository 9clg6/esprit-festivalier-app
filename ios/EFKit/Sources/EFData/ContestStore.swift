import EFDomain
import Foundation

public enum ContestError: Error, Equatable {
    case closed, alreadyParticipating
}

/// Contest participations kept on the device in `contests.json` (ADR-004; demo mode, no server).
/// One per (contest, account). An unreadable file reads as empty and is kept aside, like the favorites.
public actor ContestStore {
    private var file: LocalJSONFile<ContestParticipation>
    private let now: @Sendable () -> Date
    private let calendar: Calendar
    public private(set) var participations: [ContestParticipation]

    public init(directory: URL, now: @escaping @Sendable () -> Date = { Date() }, calendar: Calendar) {
        var file = LocalJSONFile<ContestParticipation>(directory.appending(path: "contests.json"))
        participations = file.read()
        self.file = file
        self.now = now
        self.calendar = calendar
    }

    /// Reads the file again, after something else changed it (the account deletion erases it).
    public func reload() { participations = file.read() }

    public func participation(contestId: Contest.ID, accountId: String) -> ContestParticipation? {
        participations.first { $0.contestId == contestId && $0.accountId == accountId }
    }

    @discardableResult
    public func participate(
        in contest: Contest, as session: AuthSession, isPremium: Bool, festivalOptIn: Bool
    ) throws -> ContestParticipation {
        guard participation(contestId: contest.id, accountId: session.userId) == nil else {
            throw ContestError.alreadyParticipating
        }
        guard contest.isOpen(at: now(), calendar: calendar) else { throw ContestError.closed }
        let made = ContestParticipation(
            contestId: contest.id, accountId: session.userId, entries: contest.entries(isPremium: isPremium),
            festivalOptIn: festivalOptIn, createdAt: now())
        let updated = participations + [made]
        try file.write(updated, now: now())
        participations = updated
        return made
    }
}
