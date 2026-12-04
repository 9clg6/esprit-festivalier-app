import EFDomain
import Foundation
import Observation

/// The invitations I received: one card per festival on E9, a banner on E5 (FR-044).
@MainActor @Observable
public final class InvitationsModel {
    private let service: any SocialService
    private let social: SocialModel
    private let festivals: any FestivalSource
    private let now: () -> Date
    public private(set) var cards: [InvitationCardContent] = []
    /// The last known cards are shown, with the banner.
    public private(set) var isOffline = false
    /// The last refusal, nil after a success.
    public private(set) var message: String?

    public init(
        service: any SocialService, social: SocialModel, festivals: any FestivalSource, now: @escaping () -> Date
    ) {
        self.service = service
        self.social = social
        self.festivals = festivals
        self.now = now
    }

    /// Keeps the last good cards on error. No account or no profile: no card, no error.
    public func load() async {
        do {
            let received = try await service.invitations().received
            let catalog = try await festivals.festivals(updatedSince: nil)
            cards = InvitationCards.cards(from: received, festivals: catalog, now: now())
            isOffline = false
        } catch SocialError.signedOut, SocialError.noProfile {
            cards = []
            isOffline = false
        } catch {
            isOffline = true
        }
    }

    public func banner(for festival: Festival.ID) -> InvitationCardContent? { cards.first { $0.id == festival } }

    /// « J'y vais ! »: going accepts the invitations (rule 7) and makes the festival a favorite (rule 8).
    public func accept(_ card: InvitationCardContent) async {
        await social.setGoing(true, festival: card.festival.id)
        message = nil
        cards.removeAll { $0.id == card.id }
        await load()
    }

    /// « Pas cette fois »: refused offline, the card stays.
    public func decline(_ card: InvitationCardContent) async {
        do {
            for id in card.invitationIDs { try await service.answer(invitation: id, going: false) }
            message = nil
            cards.removeAll { $0.id == card.id }
            await load()
        } catch {
            message = SocialMessage.text(for: error)
        }
    }
}
