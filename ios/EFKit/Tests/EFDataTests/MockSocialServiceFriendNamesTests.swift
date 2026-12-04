import Foundation
import Testing
import EFDomain
import EFData

// STORY-069, "with a profile, the demo friends who go are named" (ADR-008 §3 rules 5 and 10, §5 scenario:
// 3 simulated friends at profile creation; PRD FR-043: names for friends only, never me).
// Moved from STORY-068: a profile is created by `saveProfile`.
// OPEN QUESTION: the third spec reads "the total does not depend on my profile". ADR-008 §5 words the
// total as "stable number + friends who go + me", which would make it depend on the friends.

@Suite struct MockSocialServiceFriendNamesTests {
    private func serviceWithProfile() async throws -> MockSocialService {
        let directory = temporaryDirectory()
        let service = makeSocial(in: directory, auth: try await signedInAuth(in: directory))
        _ = try await service.saveProfile(pseudo: try #require(Pseudo("lea.demo")), displayName: "Léa")
        return service
    }

    @Test func withAProfileSomeDemoFestivalNamesFriendsWhoGo() async throws {
        let service = try await serviceWithProfile()
        var named: [SocialProfile] = []
        for id in try await demoFestivalIDs() {
            named += try await service.participants(of: id).friends
        }

        #expect(!named.isEmpty)
        #expect(named.allSatisfy { !$0.displayName.isEmpty })
    }

    @Test func theNamedPeopleAreMyFriendsAndNeverMe() async throws {
        let service = try await serviceWithProfile()
        let friendIDs = Set(try await service.friends().map { $0.profile.id })
        let myID = try #require(try await service.me()?.profile.id)

        for id in try await demoFestivalIDs() {
            let participants = try await service.participants(of: id)
            #expect(participants.friends.allSatisfy { friendIDs.contains($0.id) })
            #expect(!participants.friends.contains { $0.id == myID })
            #expect(participants.total.map { $0 >= participants.friends.count } ?? true)
        }
    }

    @Test func theTotalStaysTheSameWhateverMyProfile() async throws {
        let withProfile = try await serviceWithProfile()
        let without = makeSocial(in: temporaryDirectory())

        for id in try await demoFestivalIDs() {
            let named = try await withProfile.participants(of: id)
            let anonymous = try await without.participants(of: id)
            #expect(named.total == anonymous.total, "total of \(id) depends on the profile")
        }
    }
}
