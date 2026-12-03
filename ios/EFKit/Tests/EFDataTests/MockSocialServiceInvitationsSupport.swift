import Foundation
import Testing
import EFDomain
import EFData

// Shared helpers for the STORY-070 specs (mock social service: invitations and events).
// Need: docs/sprint-plan STORY-070, ADR-008 §3 (rules 1, 6, 7, 9, 10, 12) and §5, PRD FR-044 and FR-045.
// Everything goes through the public `SocialService` API. The demo festivals all end after the hand
// clock's start (2026-11-18) except "trans-musicales" (ends 2026-12-06): moving the clock a month
// ends it. The scenario friends are demo-user-01, 02 and 04; 04 does not accept invitations.

/// A festival nobody of the scenario friends goes to: I go there to invite whoever I want.
let myFestival = "trans-musicales"

/// Signed in, with a profile, and going to `myFestival`.
func deviceGoingToMyFestival() async throws -> Device {
    let (device, _) = try await deviceWithProfile()
    try await device.service.setGoing(true, festival: myFestival)
    return device
}

/// One of my friends, chosen by what they answer to invitations.
func friend(accepting: Bool, on device: Device) async throws -> SocialProfile {
    let ids = Set(try await device.service.friends().map(\.profile.id))
    let demo = try #require(try demoPeople().first { ids.contains($0.id) && $0.acceptsInvitations == accepting })
    return try #require(try await device.service.friends().first { $0.profile.id == demo.id }).profile
}

func sentInvitations(on device: Device, to id: SocialProfile.ID? = nil) async throws -> [Invitation] {
    try await device.service.invitations().sent.filter { id == nil || $0.to.id == id }
}

func pendingSent(on device: Device, festival: Festival.ID? = nil) async throws -> [Invitation] {
    try await sentInvitations(on: device).filter {
        $0.status == .pending && (festival == nil || $0.festivalId == festival)
    }
}

func pendingReceived(on device: Device) async throws -> [Invitation] {
    try await device.service.invitations().received.filter { $0.status == .pending }
}

/// The people whose "going" answer to my invitation was announced.
func invitationAnswerers(_ events: [SocialEvent]) -> [SocialProfile.ID] {
    events.compactMap { if case .invitationAccepted(let person, _) = $0 { person.id } else { nil } }
}

func acceptedRequesters(_ events: [SocialEvent]) -> [SocialProfile.ID] {
    events.compactMap { if case .friendRequestAccepted(let person) = $0 { person.id } else { nil } }
}

func receivedInvitationEvents(_ events: [SocialEvent]) -> [Invitation] {
    events.compactMap { if case .invitationReceived(let invitation) = $0 { invitation } else { nil } }
}

func receivedRequestEvents(_ events: [SocialEvent]) -> [FriendRequest] {
    events.compactMap { if case .friendRequestReceived(let request) = $0 { request } else { nil } }
}
