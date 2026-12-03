import Foundation
import Testing
import EFDomain
import EFData

// STORY-068, "with a profile, the demo friends who go are named" (ADR-008 §3 rule 5, §5 scenario).
// OPEN QUESTION, see the report: a profile is created by `saveProfile`, which is STORY-069. This
// file needs that one method (and its scenario of 3 simulated friends); it cannot go green in
// STORY-068 alone.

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
