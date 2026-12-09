import Foundation
import Testing
import EFDomain
import EFData

// STORY-078, FR-047: "Exporter mes données" gets a `social` part: "mon profil, les festivals où je vais, mes amis
// (pseudo et date), les demandes et invitations envoyées et reçues, les personnes bloquées".
// Helpers `deviceWithProfile`, `signedInDevice`, `signedOutDevice`, `friend(accepting:on:)`,
// `deviceGoingToMyFestival`, `stranger(of:accepting:)` in the MockSocialService*Support files.
//
// API the implementer provides (EFData, new file SocialExport.swift; LocalDataExport.swift):
//   public struct SocialExport: Sendable, Codable, Equatable {
//       public init(profile: MyProfile? = nil, going: [GoingEntry] = [], friends: [Friend] = [],
//                   requestsReceived: [FriendRequest] = [], requestsSent: [Person] = [],
//                   invitationsReceived: [Invitation] = [], invitationsSent: [Invitation] = [],
//                   blocked: [SocialProfile] = [])
//       // `going` keeps live entries only (no tombstone), like favorites.
//   }
//   public extension SocialService {
//       /// What this device knows of the social data of the signed-in account, plus "J'y vais !" (kept without an
//       /// account). A part the service refuses (signed out, no profile, failure) is empty, never a throw.
//       func socialExport() async -> SocialExport
//   }
//   LocalDataExport.init(account:favorites:picks:reactions:reminderLead:notifications:social: SocialExport = .init(),
//                        exportedAt:)   // `social` defaults to an empty export; the key is always written
// JSON, key `social`, always present, keys sorted like the rest, dates ISO 8601:
//   profile: null | { pseudo, displayName, friendCode, findableByPseudo, hasVerifiedPhone }   (the number is
//            never read back, so it is not exported)
//   going: [{ festivalId, goingAt }]          friends: [{ pseudo, displayName, since }]
//   requests: { received: [{ pseudo, displayName, via, sentAt }], sent: [{ pseudo, displayName }] }
//   invitations: { received: [{ festivalId, from, sentAt, status }], sent: [{ festivalId, to, sentAt, status }] }
//        (`from` and `to` are the other person's pseudo; status is pending | accepted | declined as the service gives it)
//   blocked: [{ pseudo, displayName }]

private let exportedAt = try! Date("2026-12-09T08:00:00Z", strategy: .iso8601)
/// `HandClock` starts here.
private let clockStart = "2026-11-18T11:06:40Z"

private func social(of service: any SocialService) async throws -> [String: Any] {
    let export = LocalDataExport(
        account: nil, favorites: [], picks: [], reactions: [], reminderLead: .default, notifications: [:],
        social: await service.socialExport(), exportedAt: exportedAt)
    let document = try #require(JSONSerialization.jsonObject(with: export.json()) as? [String: Any])
    return try #require(document["social"] as? [String: Any])
}

private func rows(_ key: String, in social: [String: Any]) throws -> [[String: Any]] {
    try #require(social[key] as? [[String: Any]])
}

@Suite struct SocialExportTests {
    @Test func theSocialPartHasTheStableKeys() async throws {
        let (device, _) = try await deviceWithProfile()

        let part = try await social(of: device.service)

        #expect(Set(part.keys) == ["profile", "going", "friends", "requests", "invitations", "blocked"])
        #expect(Set(try #require(part["requests"] as? [String: Any]).keys) == ["received", "sent"])
        #expect(Set(try #require(part["invitations"] as? [String: Any]).keys) == ["received", "sent"])
    }

    @Test func myProfileIsExportedWithoutAnyPhoneNumber() async throws {
        let (device, me) = try await deviceWithProfile()

        let profile = try #require(try await social(of: device.service)["profile"] as? [String: Any])

        #expect(profile["pseudo"] as? String == myPseudo)
        #expect(profile["displayName"] as? String == "Léa")
        #expect(profile["friendCode"] as? String == me.friendCode)
        #expect(profile["findableByPseudo"] as? Bool == true)
        #expect(profile["hasVerifiedPhone"] as? Bool == false)
        #expect(Set(profile.keys) == ["pseudo", "displayName", "friendCode", "findableByPseudo", "hasVerifiedPhone"])
    }

    @Test func theFestivalsIGoToAreExportedWithTheirDate() async throws {
        let (device, _) = try await deviceWithProfile()
        try await device.service.setGoing(true, festival: "hellfest")

        let going = try rows("going", in: try await social(of: device.service))

        #expect(going.count == 1)
        #expect(going.first?["festivalId"] as? String == "hellfest")
        #expect(going.first?["goingAt"] as? String == clockStart)
        #expect(going.first.map { Set($0.keys) } == ["festivalId", "goingAt"])
    }

    @Test func aFestivalIStoppedGoingToIsNotExported() async throws {
        let (device, _) = try await deviceWithProfile()
        try await device.service.setGoing(true, festival: "hellfest")
        try await device.service.setGoing(false, festival: "hellfest")

        let part = try await social(of: device.service)

        // Only the `going` part: the scenario invitation to hellfest I accepted stays under invitations.received.
        let going = try rows("going", in: part)
        #expect(going.isEmpty)
        #expect(!going.contains { $0["festivalId"] as? String == "hellfest" })
        let text = try #require(String(bytes: JSONSerialization.data(withJSONObject: going), encoding: .utf8))
        #expect(!text.contains("deleted"))
    }

    @Test func myFriendsAreExportedWithPseudoNameAndSinceDate() async throws {
        let (device, _) = try await deviceWithProfile()
        let friends = try await device.service.friends()

        let exported = try rows("friends", in: try await social(of: device.service))

        #expect(exported.count == 3)
        #expect(Set(exported.compactMap { $0["pseudo"] as? String }) == Set(friends.map(\.profile.pseudo.value)))
        #expect(Set(exported.compactMap { $0["displayName"] as? String }) == Set(friends.map(\.profile.displayName)))
        #expect(exported.allSatisfy { $0["since"] as? String == clockStart })
        #expect(exported.allSatisfy { Set($0.keys) == ["pseudo", "displayName", "since"] })
    }

    @Test func aRemovedFriendIsNoLongerExported() async throws {
        let (device, _) = try await deviceWithProfile()
        let removed = try #require(try await device.service.friends().first).profile
        try await device.service.removeFriend(removed.id)

        let exported = try rows("friends", in: try await social(of: device.service))

        #expect(exported.count == 2)
        #expect(!exported.contains { $0["pseudo"] as? String == removed.pseudo.value })
    }

    @Test func requestsReceivedAndSentAreExported() async throws {
        let (device, _) = try await deviceWithProfile()
        let asker = try #require(try await device.service.requests().received.first)
        let target = try await stranger(of: device, accepting: false)
        try await device.service.requestFriend(.code(target.friendCode))

        let requests = try #require(try await social(of: device.service)["requests"] as? [String: Any])
        let received = try #require(requests["received"] as? [[String: Any]])
        let sent = try #require(requests["sent"] as? [[String: Any]])

        #expect(received.count == 1)
        #expect(received.first?["pseudo"] as? String == asker.from.pseudo.value)
        #expect(received.first?["displayName"] as? String == asker.from.displayName)
        #expect(received.first?["via"] as? String == "link")
        #expect(received.first?["sentAt"] as? String == clockStart)
        #expect(sent.count == 1)
        #expect(sent.first?["pseudo"] as? String == target.pseudo)
        #expect(sent.first.map { Set($0.keys) } == ["pseudo", "displayName"])
    }

    @Test func invitationsReceivedAndSentAreExported() async throws {
        let device = try await deviceGoingToMyFestival()
        let invited = try await friend(accepting: true, on: device)
        try await device.service.invite([invited.id], to: myFestival)
        let waiting = try #require(try await device.service.invitations().received.first)

        let invitations = try #require(try await social(of: device.service)["invitations"] as? [String: Any])
        let sent = try #require(invitations["sent"] as? [[String: Any]])
        let received = try #require(invitations["received"] as? [[String: Any]])

        #expect(sent.count == 1)
        #expect(sent.first?["festivalId"] as? String == myFestival)
        #expect(sent.first?["to"] as? String == invited.pseudo.value)
        #expect(sent.first?["status"] as? String == "pending")
        #expect(sent.first?["sentAt"] as? String == clockStart)
        #expect(sent.first.map { Set($0.keys) } == ["festivalId", "to", "sentAt", "status"])
        #expect(received.count == 1)
        #expect(received.first?["festivalId"] as? String == waiting.festivalId)
        #expect(received.first?["from"] as? String == waiting.from.pseudo.value)
        #expect(received.first.map { Set($0.keys) } == ["festivalId", "from", "sentAt", "status"])
    }

    @Test func blockedPeopleAreExportedAndLeaveTheFriends() async throws {
        let (device, _) = try await deviceWithProfile()
        let blocked = try #require(try await device.service.friends().first).profile
        try await device.service.setBlocked(true, blocked.id)

        let part = try await social(of: device.service)

        let list = try rows("blocked", in: part)
        #expect(list.count == 1)
        #expect(list.first?["pseudo"] as? String == blocked.pseudo.value)
        #expect(list.first?["displayName"] as? String == blocked.displayName)
        #expect(!(try rows("friends", in: part)).contains { $0["pseudo"] as? String == blocked.pseudo.value })
    }

    @Test func aSignedOutDeviceExportsOnlyWhatItKeptWithoutAnAccount() async throws {
        let device = signedOutDevice()
        try await device.service.setGoing(true, festival: "hellfest")

        let part = try await social(of: device.service)

        #expect(part["profile"] is NSNull)
        #expect(try rows("going", in: part).map { $0["festivalId"] as? String } == ["hellfest"])
        #expect(try rows("friends", in: part).isEmpty)
        #expect(try rows("blocked", in: part).isEmpty)
        let requests = try #require(part["requests"] as? [String: Any])
        #expect((requests["received"] as? [Any])?.isEmpty == true)
        #expect((requests["sent"] as? [Any])?.isEmpty == true)
    }

    @Test func withoutAProfileThereIsNoProfileNoFriendNoInvitation() async throws {
        let device = try await signedInDevice()

        let part = try await social(of: device.service)

        #expect(part["profile"] is NSNull)
        #expect(try rows("friends", in: part).isEmpty)
        let invitations = try #require(part["invitations"] as? [String: Any])
        #expect((invitations["received"] as? [Any])?.isEmpty == true)
    }

    @Test func theExportWithoutSocialDataStillWritesTheKey() throws {
        let export = LocalDataExport(
            account: nil, favorites: [], picks: [], reactions: [], reminderLead: .default, notifications: [:],
            exportedAt: exportedAt)

        let part = try #require(
            try JSONSerialization.jsonObject(with: export.json()) as? [String: Any])["social"] as? [String: Any]

        #expect(part?["profile"] is NSNull)
        #expect((part?["going"] as? [Any])?.isEmpty == true)
    }

    @Test func theSocialPartDecodesBack() async throws {
        let (device, _) = try await deviceWithProfile()
        try await device.service.setGoing(true, festival: "hellfest")
        let original = LocalDataExport(
            account: nil, favorites: [], picks: [], reactions: [], reminderLead: .default, notifications: [:],
            social: await device.service.socialExport(), exportedAt: exportedAt)

        #expect(try LocalDataExport(json: original.json()) == original)
    }

    @Test func theSameDataGivesTheSameBytes() async throws {
        let (device, _) = try await deviceWithProfile()
        func bytes() async throws -> Data {
            try LocalDataExport(
                account: nil, favorites: [], picks: [], reactions: [], reminderLead: .default, notifications: [:],
                social: await device.service.socialExport(), exportedAt: exportedAt
            ).json()
        }

        #expect(try await bytes() == bytes())
    }
}
