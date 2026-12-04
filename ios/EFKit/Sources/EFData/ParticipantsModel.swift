import EFDomain
import Foundation
import Observation

/// E17 « Participants » of one festival: the total, my friends who go by name, then the others by number.
@MainActor @Observable
public final class ParticipantsModel {
    public enum Screen: Equatable { case loading, list, noFriends, signedOut, noProfile, failed }

    private let service: any SocialService
    private let festival: Festival.ID
    private let isDemo: Bool
    private var isGoing = false
    private var total: Int?
    public private(set) var screen = Screen.loading
    public private(set) var friends: [SocialProfile] = []
    /// The last known state is shown, with the banner.
    public private(set) var isOffline = false

    public init(service: any SocialService, festival: Festival.ID, isDemo: Bool) {
        self.service = service
        self.festival = festival
        self.isDemo = isDemo
    }

    /// The same words as the E5 block.
    public var totalText: String? { GoingBlock.text(total: total, isGoing: isGoing) }
    /// « Inviter »: I go and have a profile.
    public var canInvite: Bool { isGoing && (screen == .list || screen == .noFriends) }
    public var goingLine: String? { isGoing ? "Tu y vas ✓" : nil }
    public var friendsTitle: String? { friends.isEmpty ? nil : "Tes amis (\(friends.count))" }

    /// Everyone going who is neither named nor me.
    public var othersText: String? {
        guard let total else { return nil }
        let others = total - friends.count - (isGoing ? 1 : 0)
        return others > 0 ? "et \(others) autre\(others > 1 ? "s" : "") festivalier\(others > 1 ? "s" : "")" : nil
    }

    public var emptyMessage: String? {
        switch screen {
        case .signedOut: "Connecte-toi pour voir tes amis qui y vont"
        case .noProfile: "Crée ton profil pour voir tes amis qui y vont."
        case .noFriends: "Aucun de tes amis n'y va encore"
        case .loading, .list, .failed: nil
        }
    }

    /// STORY-084: said on the screens that list participants.
    public var privacyLine: String? {
        screen == .list || screen == .noFriends ? "Seuls tes amis voient ton nom." : nil
    }

    public var demoCaption: String? {
        isDemo && total != nil && screen != .failed && screen != .loading ? SocialMessage.demoCaption : nil
    }

    /// Keeps the last good state when it fails after a success.
    public func load() async {
        do {
            let loaded = try await service.participants(of: festival)
            let going = try await service.going().contains { $0.festivalId == festival && !$0.deleted }
            let next: Screen
            do {
                next = try await service.me() == nil ? .noProfile : (loaded.friends.isEmpty ? .noFriends : .list)
            } catch SocialError.signedOut {
                next = .signedOut
            }
            friends = loaded.friends
            total = loaded.total
            isGoing = going
            isOffline = false
            screen = next
        } catch {
            if screen == .list || screen == .noFriends { isOffline = true } else { screen = .failed }
        }
    }
}
