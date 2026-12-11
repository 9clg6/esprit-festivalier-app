import EFData
import EFDomain
import Foundation
import Observation

/// One contest screen (STORY-046): the contest, my participation, and « Participer ».
@MainActor @Observable
final class ContestModel {
    enum State {
        case loading
        case loaded(Contest, festivalName: String)
        case failed
    }

    private(set) var state = State.loading
    private(set) var participation: ContestParticipation?
    /// « Recevoir les nouvelles du festival »: off at first, never required.
    var festivalOptIn = false
    private let id: Contest.ID
    private let source: any ContestSource
    private let store: ContestStore
    private let festivals: any FestivalSource

    init(id: Contest.ID, source: any ContestSource, store: ContestStore, festivals: any FestivalSource) {
        self.id = id
        self.source = source
        self.store = store
        self.festivals = festivals
    }

    func load(session: AuthSession?) async {
        if case .loaded = state {} else {
            do {
                guard let contest = try await source.contests().first(where: { $0.id == id }) else {
                    state = .failed
                    return
                }
                let name = (try? await festivals.festival(id: contest.festivalId))?.festival.name
                state = .loaded(contest, festivalName: name ?? "")
            } catch {
                state = .failed
                return
            }
        }
        await loadParticipation(session: session)
    }

    func loadParticipation(session: AuthSession?) async {
        guard let session else {
            participation = nil
            return
        }
        participation = await store.participation(contestId: id, accountId: session.userId)
    }

    /// Premium does not exist in the app yet: every account is free.
    func participate(session: AuthSession) async {
        guard case .loaded(let contest, _) = state else { return }
        // A closed or already-joined contest changes nothing: the screen re-reads what is stored.
        _ = try? await store.participate(
            in: contest, as: session, isPremium: false, festivalOptIn: festivalOptIn)
        await loadParticipation(session: session)
    }
}
