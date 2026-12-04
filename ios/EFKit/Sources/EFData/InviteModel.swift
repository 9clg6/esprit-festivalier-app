import EFDomain
import Foundation
import Observation

/// E21 « Inviter des amis »: my friends for one festival, those who go or are invited greyed (FR-044, rule 6).
@MainActor @Observable
public final class InviteModel {
    public enum Screen: Equatable { case loading, list, noFriends, nobodyToInvite, failed }
    public enum Availability: Equatable { case available, alreadyGoing, alreadyInvited }

    public struct Row: Equatable, Identifiable {
        public let profile: SocialProfile
        public let availability: Availability
        public var id: SocialProfile.ID { profile.id }
        public var statusText: String? {
            switch availability {
            case .available: nil
            case .alreadyGoing: "y va"
            case .alreadyInvited: "invité"
            }
        }
    }

    private let service: any SocialService
    private let festival: Festival
    private let isDemo: Bool
    private var myName = ""
    private var isSending = false
    public private(set) var screen = Screen.loading
    public private(set) var rows: [Row] = []
    public private(set) var selected: Set<SocialProfile.ID> = []
    /// The offline refusal, nil after a success.
    public private(set) var message: String?
    public private(set) var confirmation: String?
    /// The sheet closes (after a send).
    public private(set) var isDone = false

    public init(service: any SocialService, festival: Festival, isDemo: Bool) {
        self.service = service
        self.festival = festival
        self.isDemo = isDemo
    }

    public var title: String { "Inviter des amis" }
    public var subtitle: String { festival.name }
    public var footer: String? {
        screen == .loading || screen == .failed ? nil : "Ils recevront « \(myName) t'invite : \(festival.name) »."
    }
    public var canSend: Bool { !selected.isEmpty }

    public var sendTitle: String {
        switch selected.count {
        case 0: "Inviter"
        case 1: "Inviter 1 ami"
        default: "Inviter \(selected.count) amis"
        }
    }

    public var emptyMessage: String? {
        switch screen {
        case .noFriends: "Tu n'as pas encore d'amis"
        case .nobodyToInvite: "Tous tes amis y vont ou sont déjà invités"
        case .loading, .list, .failed: nil
        }
    }

    public var emptyActionTitle: String? { screen == .noFriends ? "Ajouter un ami" : nil }
    public var demoCaption: String? { isDemo && screen == .list ? SocialMessage.demoCaption : nil }

    public func load() async {
        do {
            let friends = try await service.friends().map(\.profile)
            let going = Set(try await service.participants(of: festival.id).friends.map(\.id))
            let invited = Set(try await service.invitations().sent.filter { $0.festivalId == festival.id }.map(\.to.id))
            myName = try await service.me()?.profile.displayName ?? ""
            rows = friends.map { friend in
                let availability: Availability = going.contains(friend.id)
                    ? .alreadyGoing : (invited.contains(friend.id) ? .alreadyInvited : .available)
                return Row(profile: friend, availability: availability)
            }
            selected = selected.intersection(rows.filter { $0.availability == .available }.map(\.id))
            if rows.isEmpty {
                screen = .noFriends
            } else {
                screen = rows.allSatisfy { $0.availability != .available } ? .nobodyToInvite : .list
            }
        } catch {
            screen = .failed
        }
    }

    public func toggle(_ id: SocialProfile.ID) {
        guard rows.contains(where: { $0.id == id && $0.availability == .available }) else { return }
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
    }

    /// All or nothing; nothing is queued offline.
    public func send() async {
        guard canSend, !isSending else { return }
        isSending = true
        defer { isSending = false }
        do {
            try await service.invite(rows.map(\.id).filter(selected.contains), to: festival.id)
            message = nil
            confirmation = "Invitation envoyée"
            isDone = true
        } catch {
            message = SocialMessage.text(for: error)
        }
    }
}
