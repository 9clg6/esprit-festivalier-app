import EFDomain
import Foundation
import Observation

/// Opening `espritfestivalier://ami/<code>` (FR-040): E20 on the person, or the reason there is none.
@MainActor @Observable
public final class FriendLinkOpener {
    public enum Outcome: Equatable { case person, mine, invalid, signedOut, noProfile, offline, failed }

    private let service: any SocialService
    private let isDemo: Bool
    private var last: FriendLink?
    public private(set) var outcome: Outcome?
    public private(set) var sheet: PersonSheetModel?
    public private(set) var notice: String?

    public init(service: any SocialService, isDemo: Bool) {
        self.service = service
        self.isDemo = isDemo
    }

    /// A friend link, working or dead: the app opens its friend screen for it.
    public static func handles(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "espritfestivalier" && url.host == "ami"
    }

    /// False: not a friend link, nothing is shown. A dead friend link answers true: the message is shown.
    @discardableResult
    public func open(_ url: URL) async -> Bool {
        guard Self.handles(url) else { return false }
        last = FriendLink(url: url)
        guard last != nil else {
            show(.invalid)
            return true
        }
        await resume()
        return true
    }

    /// Opens the last link again: after the sign-in, the profile, or when the network is back.
    public func resume() async {
        guard let link = last else { return }
        do {
            let person = try await service.person(code: link.code)
            let isMine = person.relation == .me
            sheet = PersonSheetModel(
                service: service, person: person, isDemo: isDemo, linkCode: isMine ? nil : link.code)
            outcome = isMine ? .mine : .person
            notice = isMine ? sheet?.notice : nil
        } catch {
            switch error as? SocialError {
            case .signedOut: show(.signedOut)
            case .noProfile: show(.noProfile)
            case .offline: show(.offline)
            case .unknownCode: show(.invalid)
            default:
                show(.failed)
                notice = SocialMessage.text(for: error)
            }
        }
    }

    public func dismiss() {
        last = nil
        sheet = nil
        outcome = nil
        notice = nil
    }

    private func show(_ outcome: Outcome) {
        sheet = nil
        self.outcome = outcome
        switch outcome {
        case .invalid: notice = "Ce lien n'est plus valable"
        case .offline: notice = SocialMessage.offline
        default: notice = nil
        }
    }
}
