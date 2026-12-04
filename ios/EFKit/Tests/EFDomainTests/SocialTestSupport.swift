import Foundation
import EFDomain

// Shared builders for the STORY-067 specs.
// Assumed memberwise public initialisers, in the order of the ADR-008 §2 declarations:
//   SocialProfile(id:pseudo:displayName:)
//   Invitation(id:festivalId:from:to:sentAt:status:)
//   Festival(...) is the existing initialiser.

let socialNow = Date(timeIntervalSince1970: 1_800_000_000)

func profile(_ id: String) -> SocialProfile {
    SocialProfile(id: id, pseudo: Pseudo("u." + id) ?? Pseudo("fixture")!, displayName: id.capitalized)
}

func festival(_ id: String, endsIn days: Double) -> Festival {
    Festival(
        id: id, name: id, city: "Ville", latitude: 48, longitude: 2,
        startDate: socialNow.addingTimeInterval((days - 3) * 86_400),
        endDate: socialNow.addingTimeInterval(days * 86_400),
        website: URL(string: "https://example.org")!, description: "")
}

func invitation(
    _ id: String, from: String, to: String, festival: String = "hellfest",
    status: Invitation.Status = .pending
) -> Invitation {
    Invitation(
        id: id, festivalId: festival, from: profile(from), to: profile(to),
        sentAt: socialNow, status: status)
}

typealias Edge = SocialRules.Edge

func pair(_ a: String, _ b: String) -> FriendPair { FriendPair(a, b) ?? FriendPair("fixture.a", "fixture.b")! }
