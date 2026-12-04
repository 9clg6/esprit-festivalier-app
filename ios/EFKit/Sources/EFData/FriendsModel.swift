import EFDomain
import Foundation
import Observation

/// E18 « Amis », which E12 also reads for the number of requests waiting: one instance for both.
@MainActor @Observable
public final class FriendsModel {
    public enum Screen: Equatable { case loading, signedOut, noProfile, noFriends, list, failed }

    private let service: any SocialService
    private let isDemo: Bool
    private var friendToRemove: Friend?
    public private(set) var screen = Screen.loading
    public private(set) var requests: [FriendRequest] = []
    public private(set) var friends: [Friend] = []
    public private(set) var sent: [Person] = []
    public private(set) var blocked: [SocialProfile] = []
    /// The last known lists are shown, with the banner.
    public private(set) var isOffline = false
    public private(set) var message: String?
    public private(set) var pendingPrompt: SocialPrompt?

    /// `isDemo`: the service is the simulated one.
    public init(service: any SocialService, isDemo: Bool) {
        self.service = service
        self.isDemo = isDemo
    }

    /// E18 offers « ＋ » once it shows a list (or its empty state), that is with a profile.
    public var canAddFriend: Bool { screen == .list || screen == .noFriends }
    public var pendingRequestCount: Int { screen == .list || screen == .noFriends ? requests.count : 0 }
    public var demoCaption: String? { isDemo && screen == .list ? SocialMessage.demoCaption : nil }

    /// Keeps the last good lists when it fails after a success.
    public func load() async {
        do {
            let friends = try await service.friends()
            let asked = try await service.requests()
            let blocked = try await service.blocked()
            self.friends = friends
            requests = asked.received
            sent = asked.sent
            self.blocked = blocked
            isOffline = false
            // A blocked person alone keeps the list: that is where she is unblocked.
            let isEmpty = friends.isEmpty && requests.isEmpty && sent.isEmpty && blocked.isEmpty
            screen = isEmpty ? .noFriends : .list
        } catch SocialError.signedOut {
            clear(to: .signedOut)
        } catch SocialError.noProfile {
            clear(to: .noProfile)
        } catch {
            if screen == .list || screen == .noFriends { isOffline = true } else { screen = .failed }
        }
    }

    public func answer(_ request: FriendRequest, accept: Bool) async {
        await act { try await $0.answer(request: request.id, accept: accept) }
    }

    /// Asks first: nothing changes until `confirmPrompt`.
    public func askRemove(_ friend: Friend) {
        friendToRemove = friend
        pendingPrompt = .removeFriend(named: friend.profile.displayName)
    }

    public func confirmPrompt() async {
        guard let friend = friendToRemove else { return }
        cancelPrompt()
        await act { try await $0.removeFriend(friend.profile.id) }
    }

    public func cancelPrompt() {
        friendToRemove = nil
        pendingPrompt = nil
    }

    public func cancelRequest(to id: SocialProfile.ID) async {
        await act { try await $0.cancelRequest(to: id) }
    }

    public func unblock(_ id: SocialProfile.ID) async {
        await act { try await $0.setBlocked(false, id) }
    }

    private func act(_ action: (any SocialService) async throws -> Void) async {
        do {
            try await action(service)
            message = nil
            await load()
        } catch {
            message = SocialMessage.text(for: error)
        }
    }

    private func clear(to screen: Screen) {
        friends = []
        requests = []
        sent = []
        blocked = []
        isOffline = false
        self.screen = screen
    }
}
