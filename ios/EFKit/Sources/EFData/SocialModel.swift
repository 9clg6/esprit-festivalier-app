import EFDomain
import Foundation
import Observation

/// What `SocialModel` needs from the app's favorites (rule 8): read, and set a target.
@MainActor
public protocol FavoriteSetting: AnyObject {
    func contains(_ id: Festival.ID) -> Bool
    /// Idempotent: the same value twice changes nothing.
    func setFavorite(_ id: Festival.ID, _ isFavorite: Bool) async
}

/// "J'y vais" for the screens (STORY-071): the button shows its target at once, the write follows, and
/// rule 8 ties it to the favorites. Works without an account (FR-037).
@MainActor @Observable
public final class SocialModel {
    private let service: any SocialService
    private let favorites: any FavoriteSetting
    private let now: () -> Date
    private var going: Set<Festival.ID> = []
    private var hasProfile = false
    private var participants: [Festival.ID: Participants] = [:]

    public init(service: any SocialService, favorites: any FavoriteSetting, now: @escaping () -> Date) {
        self.service = service
        self.favorites = favorites
        self.now = now
    }

    /// Keeps the last good state on error.
    public func load() async {
        if let entries = try? await service.going() { going = Set(entries.filter { !$0.deleted }.map(\.festivalId)) }
        do {
            hasProfile = try await service.me() != nil
        } catch SocialError.signedOut {
            hasProfile = false
        } catch {
            // Offline: the last known answer stands.
        }
    }

    /// « Inviter » (E5): I go, I have a profile and the festival is not over.
    public func canInvite(to festival: Festival) -> Bool {
        hasProfile && isGoing(festival.id) && festival.endDate >= now()
    }

    /// E20: the festivals of `festivals` I can invite that friend to, by start date; [] when she is not my friend
    /// or the service fails.
    public func festivalsToInvite(_ friend: SocialProfile.ID, among festivals: [Festival]) async -> [Festival] {
        guard hasProfile, let friends = try? await service.friends(),
              friends.contains(where: { $0.profile.id == friend }),
              let hers = try? await service.festivals(of: friend), let sent = try? await service.invitations().sent
        else { return [] }
        let invited = Set(sent.filter { $0.to.id == friend }.map(\.festivalId))
        return festivals
            .filter { isGoing($0.id) && $0.endDate >= now() && !hers.contains($0.id) && !invited.contains($0.id) }
            .sorted { ($0.startDate, $0.name) < ($1.startDate, $1.name) }
    }

    public func isGoing(_ id: Festival.ID) -> Bool { going.contains(id) }

    /// Going also makes the festival a favorite (rule 8); no longer going keeps it.
    public func setGoing(_ going: Bool, festival id: Festival.ID) async {
        if going { self.going.insert(id) } else { self.going.remove(id) }
        if going { await favorites.setFavorite(id, true) }
        do {
            try await service.setGoing(going, festival: id)
        } catch {
            await load()
        }
        await loadParticipants(of: id)
    }

    /// True only for a favorite I go to. Changes nothing.
    public func needsConfirmationToRemoveFavorite(_ id: Festival.ID) -> Bool {
        favorites.contains(id) && isGoing(id)
    }

    /// After the user confirmed.
    public func removeFavoriteAndGoing(_ id: Festival.ID) async {
        await setGoing(false, festival: id)
        await favorites.setFavorite(id, false)
    }

    /// Keeps the last good value on error.
    public func loadParticipants(of id: Festival.ID) async {
        if let loaded = try? await service.participants(of: id) { participants[id] = loaded }
    }

    /// E9: « J'y vais · 2 amis y vont »; nil when I do not go. Friends count once the participants are loaded.
    public func goingMention(for id: Festival.ID) -> String? {
        GoingMention.text(isGoing: isGoing(id), friendCount: participants[id]?.friends.count ?? 0)
    }

    /// E5: what the festival sheet says, with my « J'y vais » state and the friends who go.
    public func sheet(
        for detail: FestivalDetail, artists: [Artist], invitation: InvitationCardContent?, calendar: Calendar
    ) -> FestivalSheet {
        FestivalSheet(
            detail: detail, artists: artists, participants: participants[detail.festival.id],
            isGoing: isGoing(detail.festival.id), invitation: invitation, calendar: calendar, now: now())
    }

    public func block(for festival: Festival) -> GoingBlock? {
        GoingBlock(
            festival: festival, isGoing: isGoing(festival.id), participants: participants[festival.id], now: now())
    }
}
