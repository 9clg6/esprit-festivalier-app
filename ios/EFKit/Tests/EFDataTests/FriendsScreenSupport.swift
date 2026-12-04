import Foundation
import EFDomain
import EFData

// Shared helpers for the STORY-072 specs (profile form, Friends screen, person sheet).
// Need: docs/sprint-plan STORY-072; PRD FR-038, FR-039, FR-046; ADR-008 §3 and §10; UX E12, E18, E20, E22
// ("Social : états et hors ligne": request, block, report, accept, refuse, remove offline answer
// « Pas de réseau. Réessaie plus tard. » and queue nothing).
// Real `MockSocialService` everywhere (injected hand clock, answer delay 30 s) except where the network must
// fail: `SwitchableService` forwards to the mock and throws `SocialError.offline` while `isOffline` is set.
// It reuses `Device`, `HandClock`, `deviceWithProfile`, `signedInDevice`, `signedOutDevice`, `stranger(of:accepting:)`
// and `letTheFriendsAnswer` of MockSocialServiceFriendsSupport.swift.

let offlineMessage = "Pas de réseau. Réessaie plus tard."

final class OfflineSwitch: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false

    var isOffline: Bool {
        get { lock.withLock { value } }
        set { lock.withLock { value = newValue } }
    }

    func check() throws { if isOffline { throw SocialError.offline } }

    // STORY-073: what `matchNumbers` was called with, one entry per call, to check what leaves the device.
    private var matchCalls: [[PhoneNumber]] = []
    var numbersSentForMatching: [[PhoneNumber]] { lock.withLock { matchCalls } }
    func recordMatching(_ numbers: [PhoneNumber]) { lock.withLock { matchCalls.append(numbers) } }

    // STORY-074: what `requestFriend` was called with, one entry per call, to check a request goes out `via` the link.
    private var targets: [FriendTarget] = []
    var requestedTargets: [FriendTarget] { lock.withLock { targets } }
    func recordRequest(_ target: FriendTarget) { lock.withLock { targets.append(target) } }
}

struct SwitchableService: SocialService {
    let base: any SocialService
    let network: OfflineSwitch

    func me() async throws -> MyProfile? { try network.check(); return try await base.me() }
    func saveProfile(pseudo: Pseudo, displayName: String) async throws -> MyProfile {
        try network.check()
        return try await base.saveProfile(pseudo: pseudo, displayName: displayName)
    }
    func setFindableByPseudo(_ findable: Bool) async throws -> MyProfile {
        try network.check()
        return try await base.setFindableByPseudo(findable)
    }
    func resetFriendCode() async throws -> MyProfile { try network.check(); return try await base.resetFriendCode() }
    func sendPhoneCode(to phone: PhoneNumber) async throws { try network.check(); try await base.sendPhoneCode(to: phone) }
    func verifyPhone(_ phone: PhoneNumber, code: String) async throws -> MyProfile {
        try network.check()
        return try await base.verifyPhone(phone, code: code)
    }
    func removePhone() async throws -> MyProfile { try network.check(); return try await base.removePhone() }
    func going() async throws -> [GoingEntry] { try await base.going() }
    func setGoing(_ going: Bool, festival: Festival.ID) async throws { try await base.setGoing(going, festival: festival) }
    // STORY-075: E17 reads the participants and must fail offline like the rest.
    func participants(of festival: Festival.ID) async throws -> Participants {
        try network.check()
        return try await base.participants(of: festival)
    }
    func friends() async throws -> [Friend] { try network.check(); return try await base.friends() }
    func requests() async throws -> (received: [FriendRequest], sent: [Person]) {
        try network.check()
        return try await base.requests()
    }
    func search(pseudoPrefix: String) async throws -> [Person] {
        try network.check()
        return try await base.search(pseudoPrefix: pseudoPrefix)
    }
    func person(code: String) async throws -> Person { try network.check(); return try await base.person(code: code) }
    // STORY-073
    func matchNumbers(_ numbers: [PhoneNumber]) async throws -> [Person] {
        try network.check()
        network.recordMatching(numbers)
        return try await base.matchNumbers(numbers)
    }
    func requestFriend(_ target: FriendTarget) async throws {
        try network.check()
        network.recordRequest(target)
        try await base.requestFriend(target)
    }
    func answer(request id: FriendRequest.ID, accept: Bool) async throws {
        try network.check()
        try await base.answer(request: id, accept: accept)
    }
    func cancelRequest(to id: SocialProfile.ID) async throws { try network.check(); try await base.cancelRequest(to: id) }
    func removeFriend(_ id: SocialProfile.ID) async throws { try network.check(); try await base.removeFriend(id) }
    func festivals(of friend: SocialProfile.ID) async throws -> [Festival.ID] {
        try network.check()
        return try await base.festivals(of: friend)
    }
    func invitations() async throws -> (received: [Invitation], sent: [Invitation]) {
        try network.check()
        return try await base.invitations()
    }
    func invite(_ friends: [SocialProfile.ID], to festival: Festival.ID) async throws {
        try network.check()
        try await base.invite(friends, to: festival)
    }
    func answer(invitation id: Invitation.ID, going: Bool) async throws {
        try network.check()
        try await base.answer(invitation: id, going: going)
    }
    func blocked() async throws -> [SocialProfile] { try network.check(); return try await base.blocked() }
    func setBlocked(_ blocked: Bool, _ id: SocialProfile.ID) async throws {
        try network.check()
        try await base.setBlocked(blocked, id)
    }
    func report(_ id: SocialProfile.ID, reason: ReportReason) async throws {
        try network.check()
        try await base.report(id, reason: reason)
    }
    func events() async throws -> [SocialEvent] { try network.check(); return try await base.events() }
}

/// The device's service behind the offline switch.
func switchable(_ device: Device) -> (service: SwitchableService, network: OfflineSwitch) {
    let network = OfflineSwitch()
    return (SwitchableService(base: device.service, network: network), network)
}
