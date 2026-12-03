import Foundation
import Testing
import EFDomain
import EFData

// STORY-069, removing a friend, blocking, reporting. PRD FR-039 (remove: immediate), FR-046 (block hides
// both ways, drops requests, unblock does not bring the friendship back; a report is kept on the device),
// ADR-008 §3 rules 1 and 10, §5 ("rangé dans social.json, jamais envoyé"). A blocked person stays counted
// in `total` (rule 10).

@Suite struct MockSocialServiceSafetyTests {
    private func firstFriend(_ device: Device) async throws -> SocialProfile {
        try #require(try await device.service.friends().first).profile
    }

    // MARK: Remove a friend

    @Test func removingAFriendEndsTheFriendship() async throws {
        let (device, _) = try await deviceWithProfile()
        let friend = try await firstFriend(device)

        try await device.service.removeFriend(friend.id)

        #expect(try await !isFriend(friend.id, on: device))
        #expect(try await device.service.friends().count == 2)
    }

    @Test func aRemovedFriendCanBeAskedAgain() async throws {
        let (device, _) = try await deviceWithProfile()
        let friend = try await firstFriend(device)
        try await device.service.removeFriend(friend.id)

        let person = try await device.service.search(pseudoPrefix: String(friend.pseudo.value.prefix(4)))
            .first { $0.profile.id == friend.id }

        #expect(person?.relation == Relation.none)
    }

    @Test func aRemovedFriendIsNoLongerNamedOnAnyFestival() async throws {
        let (device, _) = try await deviceWithProfile()
        let friend = try await firstFriend(device)
        try await device.service.removeFriend(friend.id)

        for id in try await demoFestivalIDs() {
            #expect(try await !device.service.participants(of: id).friends.contains { $0.id == friend.id })
        }
    }

    // MARK: Block

    @Test func blockingAFriendEndsTheFriendshipAndListsThemAsBlocked() async throws {
        let (device, _) = try await deviceWithProfile()
        let friend = try await firstFriend(device)

        try await device.service.setBlocked(true, friend.id)

        #expect(try await !isFriend(friend.id, on: device))
        #expect(try await device.service.blocked() == [friend])
    }

    @Test func aBlockedPersonIsNeverInTheSearch() async throws {
        let (device, _) = try await deviceWithProfile()
        let friend = try await firstFriend(device)
        try await device.service.setBlocked(true, friend.id)

        for length in 3...friend.pseudo.value.count {
            let found = try await device.service.search(pseudoPrefix: String(friend.pseudo.value.prefix(length)))
            #expect(!found.contains { $0.profile.id == friend.id })
        }
    }

    @Test func aBlockedPersonIsNotFoundByTheirCode() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        try await device.service.setBlocked(true, other.id)

        #expect(await socialError { try await device.service.person(code: other.friendCode) } == .unknownCode)
        #expect(try await device.service.blocked().map(\.id) == [other.id])
    }

    @Test func aBlockedPersonCannotBeAskedByAnyMeans() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        try await device.service.setBlocked(true, other.id)

        _ = await socialError { try await device.service.requestFriend(.code(other.friendCode)) }
        _ = await socialError { try await device.service.requestFriend(.pseudo(try pseudo(other.pseudo))) }
        _ = await socialError { try await device.service.requestFriend(.phone(try #require(PhoneNumber(other.phone)))) }
        letTheFriendsAnswer(device)

        #expect(try await device.service.requests().sent.isEmpty)
        #expect(try await !isFriend(other.id, on: device))
    }

    @Test func askingABlockedNumberGivesTheSameAnswerAsAnyNumber() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        try await device.service.setBlocked(true, other.id)

        let error = await socialError { try await device.service.requestFriend(.phone(try #require(PhoneNumber(other.phone)))) }

        #expect(error == nil)
    }

    @Test func blockingTheAuthorOfAReceivedRequestDropsTheRequest() async throws {
        let (device, _) = try await deviceWithProfile()
        let request = try #require(try await device.service.requests().received.first)

        try await device.service.setBlocked(true, request.from.id)

        #expect(try await device.service.requests().received.isEmpty)
        #expect(try await !isFriend(request.from.id, on: device))
    }

    @Test func blockingSomeoneIAskedDropsMyRequestAndTheyNeverAnswer() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        try await device.service.requestFriend(.code(other.friendCode))

        try await device.service.setBlocked(true, other.id)
        letTheFriendsAnswer(device)

        #expect(try await device.service.requests().sent.isEmpty)
        #expect(try await !isFriend(other.id, on: device))
    }

    @Test func aBlockedFriendIsNeverNamedAmongTheParticipantsButStaysInTheTotal() async throws {
        let (device, _) = try await deviceWithProfile()
        let friend = try await firstFriend(device)
        var totals: [Festival.ID: Int?] = [:]
        for id in try await demoFestivalIDs() { totals[id] = try await device.service.participants(of: id).total }

        try await device.service.setBlocked(true, friend.id)

        for id in try await demoFestivalIDs() {
            let participants = try await device.service.participants(of: id)
            #expect(!participants.friends.contains { $0.id == friend.id })
            #expect(participants.total == totals[id], "the total of \(id) changed when blocking")
        }
    }

    @Test func iCannotBlockMyself() async throws {
        let (device, created) = try await deviceWithProfile()

        let error = await socialError { try await device.service.setBlocked(true, created.profile.id) }

        #expect(error != nil)
        #expect(try await device.service.blocked().isEmpty)
    }

    @Test func theBlockSurvivesARelaunch() async throws {
        let (device, _) = try await deviceWithProfile()
        let friend = try await firstFriend(device)
        try await device.service.setBlocked(true, friend.id)

        #expect(try await device.relaunched().service.blocked() == [friend])
    }

    // MARK: Unblock

    @Test func unblockingFindsThePersonAgainButDoesNotRestoreTheFriendship() async throws {
        let (device, _) = try await deviceWithProfile()
        let friend = try await firstFriend(device)
        try await device.service.setBlocked(true, friend.id)

        try await device.service.setBlocked(false, friend.id)

        #expect(try await device.service.blocked().isEmpty)
        #expect(try await !isFriend(friend.id, on: device))
        let found = try await device.service.search(pseudoPrefix: String(friend.pseudo.value.prefix(4)))
        #expect(found.first { $0.profile.id == friend.id }?.relation == Relation.none)
    }

    @Test func unblockingSomeoneNotBlockedChangesNothing() async throws {
        let (device, _) = try await deviceWithProfile()

        try await device.service.setBlocked(false, "demo-user-09")

        #expect(try await device.service.blocked().isEmpty)
        #expect(try await device.service.friends().count == 3)
    }

    // MARK: Report

    @Test(arguments: ReportReason.allCases)
    func aReportIsAcceptedForEachReason(reason: ReportReason) async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)

        try await device.service.report(other.id, reason: reason)
    }

    @Test func aReportIsKeptOnTheDevice() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)

        try await device.service.report(other.id, reason: .harassment)

        let stored = try String(contentsOf: device.directory.appending(path: "social.json"), encoding: .utf8)
        #expect(stored.contains(other.id))
        #expect(stored.contains(ReportReason.harassment.rawValue))
    }

    @Test func reportingAFriendNeitherBlocksNorRemovesThem() async throws {
        let (device, _) = try await deviceWithProfile()
        let friend = try await firstFriend(device)

        try await device.service.report(friend.id, reason: .name)

        #expect(try await isFriend(friend.id, on: device))
        #expect(try await device.service.blocked().isEmpty)
    }
}
