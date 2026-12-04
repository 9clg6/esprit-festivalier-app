import Foundation
import Testing
import EFDomain
import EFData

// STORY-069, friend requests. PRD FR-039 (acceptance, crossed requests, silent refusal, cancel, no self),
// FR-040 (by code), FR-041 (by pseudo: 3 characters, 20 results), FR-042 (by phone: the same answer
// for any number), ADR-008 §3 rules 1 to 4 and 13, §5 (simulated answers follow the injected clock).

@Suite struct MockSocialServiceRequestTests {
    // MARK: By code

    @Test func aSimulatedPersonIsFoundByTheirFriendCode() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)

        let person = try await device.service.person(code: other.friendCode)

        #expect(person.profile.id == other.id)
        #expect(person.profile.pseudo.value == other.pseudo)
        #expect(person.profile.displayName == other.displayName)
        #expect(person.relation == .none)
    }

    @Test func anUnknownCodeIsRefused() async throws {
        let (device, _) = try await deviceWithProfile()

        #expect(await socialError { try await device.service.person(code: "NOPE0000") } == .unknownCode)
    }

    @Test func requestingByCodeShowsTheRequestAsSent() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)

        try await device.service.requestFriend(.code(other.friendCode))

        let sent = try await device.service.requests().sent
        #expect(sent.map(\.profile.id) == [other.id])
        #expect(sent.first?.relation == .requestSent)
        #expect(try await device.service.person(code: other.friendCode).relation == .requestSent)
    }

    @Test func requestingAnUnknownCodeIsRefusedAndSendsNothing() async throws {
        let (device, _) = try await deviceWithProfile()

        #expect(await socialError { try await device.service.requestFriend(.code("NOPE0000")) } == .unknownCode)
        #expect(try await device.service.requests().sent.isEmpty)
    }

    @Test func iCannotAskMyselfAsAFriend() async throws {
        let (device, created) = try await deviceWithProfile()

        let error = await socialError { try await device.service.requestFriend(.code(created.friendCode)) }

        #expect(error != nil)
        #expect(try await device.service.requests().sent.isEmpty)
        #expect(try await !isFriend(created.profile.id, on: device))
    }

    // MARK: By pseudo

    @Test func searchingByTheStartOfAPseudoFindsTheSimulatedPerson() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        let prefix = String(other.pseudo.prefix(3))

        let found = try await device.service.search(pseudoPrefix: prefix)

        let match = try #require(found.first { $0.profile.id == other.id })
        #expect(match.profile.pseudo.value == other.pseudo)
        #expect(match.relation == .none)
        #expect(found.allSatisfy { $0.profile.pseudo.value.hasPrefix(prefix) })
    }

    @Test func theSearchIgnoresCase() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        let prefix = String(other.pseudo.prefix(4)).uppercased()

        let found = try await device.service.search(pseudoPrefix: prefix)

        #expect(found.contains { $0.profile.id == other.id })
    }

    @Test func twoCharactersAreNotEnoughToSearch() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        let prefix = String(other.pseudo.prefix(2))

        let found = (try? await device.service.search(pseudoPrefix: prefix)) ?? []

        #expect(found.isEmpty)
    }

    @Test func aSearchNeverReturnsMoreThanTwentyResults() async throws {
        let (device, _) = try await deviceWithProfile()

        for prefix in ["dem", "lea", "tom", "a.b", "___"] {
            #expect(try await device.service.search(pseudoPrefix: prefix).count <= 20)
        }
    }

    @Test func aFriendShowsInTheSearchAsAFriend() async throws {
        let (device, _) = try await deviceWithProfile()
        let friend = try #require(try await device.service.friends().first).profile

        let found = try await device.service.search(pseudoPrefix: String(friend.pseudo.value.prefix(4)))

        #expect(found.first { $0.profile.id == friend.id }?.relation == .friend)
    }

    @Test func requestingByPseudoShowsTheRequestAsSent() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)

        try await device.service.requestFriend(.pseudo(try pseudo(other.pseudo)))

        #expect(try await isRequested(other.id, on: device))
    }

    @Test func requestingAPseudoNobodyHasIsRefusedAndSendsNothing() async throws {
        let (device, _) = try await deviceWithProfile()

        let error = await socialError { try await device.service.requestFriend(.pseudo(try pseudo("nobody.here"))) }

        #expect(error != nil)
        #expect(try await device.service.requests().sent.isEmpty)
    }

    // MARK: By phone

    @Test func aKnownAndAnUnknownNumberGetTheSameVisibleAnswer() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        let known = try #require(PhoneNumber(other.phone))
        let unknown = try #require(PhoneNumber("06 39 98 99 99"))

        let knownError = await socialError { try await device.service.requestFriend(.phone(known)) }
        let unknownError = await socialError { try await device.service.requestFriend(.phone(unknown)) }

        #expect(knownError == nil)
        #expect(unknownError == nil)
    }

    @Test func anUnknownNumberLeavesNoTraceInMyRequests() async throws {
        let (device, _) = try await deviceWithProfile()
        let unknown = try #require(PhoneNumber("06 39 98 99 99"))

        try await device.service.requestFriend(.phone(unknown))
        letTheFriendsAnswer(device)

        #expect(try await device.service.requests().sent.isEmpty)
        #expect(try await device.service.friends().count == 3)
    }

    @Test func aKnownNumberReachesTheSimulatedPerson() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)

        try await device.service.requestFriend(.phone(try #require(PhoneNumber(other.phone))))
        letTheFriendsAnswer(device)

        #expect(try await isFriend(other.id, on: device))
    }

    @Test func aNumberWrittenTheFrenchWayReachesTheSamePerson() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        let national = "0" + other.phone.dropFirst(3)

        try await device.service.requestFriend(.phone(try #require(PhoneNumber(String(national)))))
        letTheFriendsAnswer(device)

        #expect(try await isFriend(other.id, on: device))
    }

    // MARK: Crossed requests, answers, cancel

    @Test func theScenarioRequestIsAcceptedByAnswering() async throws {
        let (device, _) = try await deviceWithProfile()
        let request = try #require(try await device.service.requests().received.first)

        try await device.service.answer(request: request.id, accept: true)

        #expect(try await isFriend(request.from.id, on: device))
        #expect(try await device.service.requests().received.isEmpty)
    }

    @Test func decliningARequestMakesNoFriendAndRemovesIt() async throws {
        let (device, _) = try await deviceWithProfile()
        let request = try #require(try await device.service.requests().received.first)

        try await device.service.answer(request: request.id, accept: false)

        #expect(try await !isFriend(request.from.id, on: device))
        #expect(try await device.service.requests().received.isEmpty)
        #expect(try await device.service.friends().count == 3)
    }

    @Test func whoDeclinedCanAskLaterAndItShowsAsSent() async throws {
        let (device, _) = try await deviceWithProfile()
        let request = try #require(try await device.service.requests().received.first)
        try await device.service.answer(request: request.id, accept: false)

        try await device.service.requestFriend(.pseudo(request.from.pseudo))

        #expect(try await isRequested(request.from.id, on: device))
    }

    @Test func askingSomeoneWhoAskedMeMakesUsFriends() async throws {
        let (device, _) = try await deviceWithProfile()
        let request = try #require(try await device.service.requests().received.first)

        try await device.service.requestFriend(.pseudo(request.from.pseudo))

        #expect(try await isFriend(request.from.id, on: device))
        #expect(try await device.service.requests().received.isEmpty)
        #expect(try await device.service.requests().sent.isEmpty)
    }

    @Test func aSentRequestCanBeCancelled() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        try await device.service.requestFriend(.code(other.friendCode))

        try await device.service.cancelRequest(to: other.id)
        letTheFriendsAnswer(device)

        #expect(try await device.service.requests().sent.isEmpty)
        #expect(try await !isFriend(other.id, on: device))
        #expect(try await device.service.person(code: other.friendCode).relation == .none)
    }

    @Test func aRefusedRequestStaysSentForeverAndCannotBeSentAgain() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: false)
        try await device.service.requestFriend(.code(other.friendCode))
        letTheFriendsAnswer(device)

        _ = await socialError { try await device.service.requestFriend(.code(other.friendCode)) }

        #expect(try await device.service.requests().sent.map(\.profile.id) == [other.id])
        #expect(try await !isFriend(other.id, on: device))
        #expect(try await device.service.person(code: other.friendCode).relation == .requestSent)
    }

    @Test func requestingTwiceKeepsASingleSentRequest() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)

        try await device.service.requestFriend(.code(other.friendCode))
        _ = await socialError { try await device.service.requestFriend(.code(other.friendCode)) }

        #expect(try await device.service.requests().sent.count == 1)
    }
}
