import EFDomain
import Foundation
import Observation

/// E19 « Mon QR » (FR-040): my link as a QR code, shared or reset. Shown offline once loaded.
@MainActor @Observable
public final class MyLinkModel {
    public enum Screen: Equatable { case loading, ready, signedOut, noProfile, failed }

    private let service: any SocialService
    private let isDemo: Bool
    private var mine: MyProfile?
    public private(set) var screen = Screen.loading
    public private(set) var message: String?
    public private(set) var pendingPrompt: SocialPrompt?

    public init(service: any SocialService, isDemo: Bool) {
        self.service = service
        self.isDemo = isDemo
    }

    public var link: FriendLink? { mine.flatMap { FriendLink(code: $0.friendCode) } }
    /// Exactly the link, nothing else.
    public var qrPayload: String? { link?.url.absoluteString }
    public var displayName: String? { mine?.profile.displayName }
    public var pseudoText: String? { mine.map { "@\($0.profile.pseudo.value)" } }
    public var shareText: String? { qrPayload.map { "Ajoute-moi sur Esprit Festivalier : \($0)" } }
    public var demoCaption: String? { isDemo && screen == .ready ? SocialMessage.demoCaption : nil }

    /// Keeps the last link when it fails after a success.
    public func load() async {
        do {
            guard let profile = try await service.me() else {
                clear(to: .noProfile)
                return
            }
            mine = profile
            screen = link == nil ? .failed : .ready
        } catch SocialError.signedOut {
            clear(to: .signedOut)
        } catch SocialError.noProfile {
            clear(to: .noProfile)
        } catch {
            if screen != .ready { screen = .failed }
        }
    }

    public func askReset() { if screen == .ready { pendingPrompt = .resetLink() } }

    public func confirmReset() async {
        guard pendingPrompt?.kind == .resetLink else { return }
        pendingPrompt = nil
        do {
            mine = try await service.resetFriendCode()
            message = nil
        } catch {
            message = SocialMessage.text(for: error)
        }
    }

    public func cancelPrompt() { pendingPrompt = nil }

    private func clear(to screen: Screen) {
        mine = nil
        self.screen = screen
    }
}
