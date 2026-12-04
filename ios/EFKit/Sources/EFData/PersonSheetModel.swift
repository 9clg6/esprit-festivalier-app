import EFDomain
import Foundation
import Observation

/// E20 « Personne »: what the sheet offers by relation, and the block and report flows (FR-039, FR-046).
@MainActor @Observable
public final class PersonSheetModel {
    public enum Action: Equatable { case requestFriend, requestSent, cancelRequest, accept, refuse }
    public enum MenuItem: Equatable { case block, report, removeFriend }
    public enum ReportStep: Equatable { case idle, choosing, sent }

    private let service: any SocialService
    private let isDemo: Bool
    /// Set when the sheet comes from a friend link: the request leaves `via` that link.
    private let linkCode: String?
    public private(set) var person: Person
    /// Friends only: nobody else's festivals are shown.
    public private(set) var festivals: [Festival.ID] = []
    public private(set) var message: String?
    public private(set) var pendingPrompt: SocialPrompt?
    public private(set) var reportStep = ReportStep.idle
    public private(set) var reportThanks: String?
    public private(set) var reportDemoNotice: String?
    /// The sheet closes: refused, blocked.
    public private(set) var isDismissed = false

    public init(service: any SocialService, person: Person, isDemo: Bool, linkCode: String? = nil) {
        self.service = service
        self.linkCode = linkCode
        self.person = person
        self.isDemo = isDemo
    }

    /// The buttons, in order; `.requestSent` is the disabled one.
    public var actions: [Action] {
        switch person.relation {
        case .none: [.requestFriend]
        case .requestSent: [.requestSent, .cancelRequest]
        case .requestReceived: [.accept, .refuse]
        case .friend, .me: []
        }
    }

    public var menu: [MenuItem] {
        switch person.relation {
        case .me: []
        case .friend: [.removeFriend, .block, .report]
        default: [.block, .report]
        }
    }

    public var notice: String? { person.relation == .me ? "C'est ton lien." : nil }
    public var demoCaption: String? { isDemo && person.relation != .me ? SocialMessage.demoCaption : nil }

    public func load() async {
        guard person.relation == .friend else { return }
        if let loaded = try? await service.festivals(of: person.profile.id) { festivals = loaded }
    }

    public func perform(_ action: Action) async {
        let profile = person.profile
        await run {
            switch action {
            case .requestSent:
                return
            case .requestFriend:
                try await $0.requestFriend(self.linkCode.map { .code($0) } ?? .pseudo(profile.pseudo))
                self.person = Person(profile: profile, relation: .requestSent)
            case .cancelRequest:
                try await $0.cancelRequest(to: profile.id)
                self.person = Person(profile: profile, relation: .none)
            case .accept, .refuse:
                let asked = try await $0.requests().received.first { $0.from.id == profile.id }
                guard let asked else { return }
                try await $0.answer(request: asked.id, accept: action == .accept)
                if action == .accept { self.person = Person(profile: profile, relation: .friend) } else {
                    self.isDismissed = true
                }
            }
        }
        await load()
    }

    /// `.block` and `.removeFriend` ask first; `.report` opens the reasons.
    public func choose(_ item: MenuItem) {
        switch item {
        case .block:
            pendingPrompt = .block(named: person.profile.displayName)
        case .removeFriend:
            pendingPrompt = .removeFriend(named: person.profile.displayName)
        case .report:
            reportStep = .choosing
            reportThanks = nil
        }
    }

    public func confirmPrompt() async {
        guard let prompt = pendingPrompt else { return }
        pendingPrompt = nil
        let profile = person.profile
        switch prompt.kind {
        case .block:
            await run {
                try await $0.setBlocked(true, profile.id)
                self.isDismissed = true
            }
        case .resetLink:
            break
        case .removeFriend:
            await run {
                try await $0.removeFriend(profile.id)
                self.person = Person(profile: profile, relation: .none)
                self.festivals = []
            }
        }
    }

    public func cancelPrompt() { pendingPrompt = nil }

    /// Back to the sheet, without reporting.
    public func closeReport() { reportStep = .idle }

    public func report(_ reason: ReportReason) async {
        let id = person.profile.id
        await run {
            try await $0.report(id, reason: reason)
            self.reportStep = .sent
            self.reportThanks = "Merci. L'association regarde sous 24 h."
            self.reportDemoNotice = self.isDemo ? "Démonstration : ce signalement n'est pas envoyé." : nil
        }
    }

    /// « Bloquer aussi »: no second confirmation.
    public func blockAfterReport() async {
        let id = person.profile.id
        await run {
            try await $0.setBlocked(true, id)
            self.isDismissed = true
        }
    }

    private func run(_ action: (any SocialService) async throws -> Void) async {
        do {
            try await action(service)
            message = nil
        } catch {
            message = SocialMessage.text(for: error)
        }
    }
}
