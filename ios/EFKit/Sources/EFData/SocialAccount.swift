import EFDomain
import Foundation

/// What `social.json` keeps for one account (ADR-008 §5). Only ids are kept for the simulated
/// people: their name and pseudo are read from `social-demo.json`.
struct SocialAccount: Codable, Equatable, Sendable {
    struct Sent: Codable, Equatable, Sendable {
        let to: SocialProfile.ID
        let sentAt: Date
    }

    struct FriendRecord: Codable, Equatable, Sendable {
        let id: SocialProfile.ID
        let since: Date
    }

    struct Report: Codable, Equatable, Sendable {
        let id: SocialProfile.ID
        let reason: ReportReason
        let date: Date
    }

    let userId: String
    var profile: SocialProfile?
    var findableByPseudo = true
    var hasVerifiedPhone = false
    /// Part of the friend code, so that a reset gives another one.
    var codeResets = 0
    var friends: [FriendRecord] = []
    var received: [FriendRequest] = []
    var sent: [Sent] = []
    var blocked: [SocialProfile.ID] = []
    var reports: [Report] = []
    /// Sent and received, kept whole; a cancelled one is removed (it no longer blocks a new one).
    var invitations: [Invitation] = []
    /// The simulated people who accepted my friend request, until `events` announces them.
    var acceptedRequests: [SocialProfile.ID] = []
    /// What `events` already returned, so that each event comes out once.
    var announced: Set<String> = []

    var friendCode: String {
        "EF" + String(stableSeed("\(userId)#\(codeResets)"), radix: 16, uppercase: true)
    }
}

/// One simulated person of `social-demo.json`.
struct DemoPerson: Decodable, Sendable {
    let id: String
    let pseudo: Pseudo
    let displayName: String
    let friendCode: String
    let phone: PhoneNumber
    let festivals: [Festival.ID]
    let acceptsRequests: Bool
    let acceptsInvitations: Bool
    /// Absent means true.
    let findableByPseudo: Bool?
    let findableByPhone: Bool?

    var isFindableByPseudo: Bool { findableByPseudo ?? true }
    var isFindableByPhone: Bool { findableByPhone ?? true }
    var profile: SocialProfile { SocialProfile(id: id, pseudo: pseudo, displayName: displayName) }

    static let all: [DemoPerson] = {
        do {
            guard let url = Bundle.module.url(forResource: "social-demo", withExtension: "json") else {
                throw CocoaError(.fileNoSuchFile)
            }
            return try JSONDecoder().decode([DemoPerson].self, from: Data(contentsOf: url))
        } catch {
            // ponytail: a corrupt bundled resource is a build defect, not a runtime case to handle.
            fatalError("Invalid bundled demo data: \(error)")
        }
    }()

    static func with(id: String) -> DemoPerson? { all.first { $0.id == id } }

    /// The scenario of a new profile: the first friends and the first asker, in file order.
    static let scenarioFriends = ["demo-user-01", "demo-user-02", "demo-user-04"]
    static let scenarioAsker = "demo-user-05"
    static let scenarioInviter = "demo-user-01"
}

/// A number made up from text alone: no clock, no random, no `hashValue` (seeded per launch).
func stableSeed(_ text: String) -> UInt64 {
    text.unicodeScalars.reduce(UInt64(5381)) { $0 &* 33 &+ UInt64($1.value) }
}
