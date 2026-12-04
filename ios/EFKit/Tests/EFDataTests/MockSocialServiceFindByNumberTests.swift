import Foundation
import Testing
import EFDomain
import EFData

// STORY-073, service level. Need: FR-041 (search at 3 characters, 20 results, blocked never shown, « On peut me
// trouver par mon pseudo »), FR-042 (a number reaches only someone who chose to be found by number; the app never
// says whether a number is registered),
// « Retrouver mes contacts » (compare a list of numbers with people findable by number; nothing kept; nobody asked).
// Assumed API and data: see AddFriendSupport.swift.

@Suite struct MockSocialServiceFindByNumberTests {
    // MARK: One number (FR-042: the request leaves, the answer never tells who is registered)

    @Test func aNumberOfSomeoneFindableSendsThemTheRequest() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try #require(try await unknownPeople(of: device).first { $0.byPhone })

        try await device.service.requestFriend(.phone(other.number))

        #expect(try await isRequested(other.id, on: device))
    }

    @Test func aNumberNobodyHasAnswersWithoutErrorAndSendsNothing() async throws {
        let (device, _) = try await deviceWithProfile()
        let unknown = try #require(PhoneNumber("06 39 98 99 99"))

        try await device.service.requestFriend(.phone(unknown))

        #expect(try await device.service.requests().sent.isEmpty)
    }

    @Test func someoneWhoCannotBeFoundByNumberAnswersLikeAnUnknownNumber() async throws {
        let (device, _) = try await deviceWithProfile()
        let hidden = try #require(try await unknownPeople(of: device).first { !$0.byPhone })

        try await device.service.requestFriend(.phone(hidden.number))

        #expect(try await isRequested(hidden.id, on: device) == false)
    }

    @Test func aBlockedPersonIsNotAskedByNumber() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try #require(try await unknownPeople(of: device).first { $0.byPhone })
        try await device.service.setBlocked(true, other.id)

        try await device.service.requestFriend(.phone(other.number))

        #expect(try await isRequested(other.id, on: device) == false)
    }

    @Test func signedOutThereIsNoAnswer() async throws {
        let device = signedOutDevice()
        let number = try #require(PhoneNumber("06 39 98 10 00"))

        #expect(await socialError { try await device.service.requestFriend(.phone(number)) } == .signedOut)
    }

    // MARK: Many numbers (« Retrouver mes contacts »)

    @Test func theMatchesAreTheFindablePeopleWhoseNumbersAreSent() async throws {
        let (device, _) = try await deviceWithProfile()
        let people = try await unknownPeople(of: device)
        let wanted = people.filter(\.byPhone).prefix(2)
        let hidden = try #require(people.first { !$0.byPhone })
        let sent = wanted.map(\.number) + [hidden.number, try #require(PhoneNumber("06 39 98 99 99"))]

        let matches = try await device.service.matchNumbers(sent)

        #expect(matches.map(\.profile.id) == wanted.map(\.id))
        #expect(matches.allSatisfy { $0.relation == Relation.none })
    }

    @Test func blockedPeopleAreNotMatched() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try #require(try await unknownPeople(of: device).first { $0.byPhone })
        try await device.service.setBlocked(true, other.id)

        #expect(try await device.service.matchNumbers([other.number]).isEmpty)
    }

    @Test func noNumbersMatchNobody() async throws {
        let (device, _) = try await deviceWithProfile()

        #expect(try await device.service.matchNumbers([]).isEmpty)
    }

    @Test func matchingSendsNoRequestAndChangesNoFriend() async throws {
        let (device, _) = try await deviceWithProfile()
        let friendsBefore = try await device.service.friends().map(\.profile.id)
        let numbers = try await unknownPeople(of: device).filter(\.byPhone).map(\.number)

        _ = try await device.service.matchNumbers(numbers)
        letTheFriendsAnswer(device)

        #expect(try await device.service.requests().sent.isEmpty)
        #expect(try await device.service.friends().map(\.profile.id) == friendsBefore)
    }

    @Test func theNumbersSentToMatchAreNotKept() async throws {
        let (device, _) = try await deviceWithProfile()
        let people = try await unknownPeople(of: device).filter(\.byPhone)
        let unknown = try #require(PhoneNumber("06 39 98 99 99"))
        _ = try await device.service.matchNumbers(people.map(\.number) + [unknown])
        try await device.service.requestFriend(.phone(unknown))

        let kept = everythingKept(in: device)
        #expect(!kept.contains("99 99") && !kept.contains("+33639989999"))
        #expect(people.allSatisfy { !kept.contains($0.number.value) })
    }

    @Test func signedOutThereAreNoMatches() async throws {
        let device = signedOutDevice()

        #expect(await socialError { try await device.service.matchNumbers([]) } == .signedOut)
    }

    // MARK: « On peut me trouver par mon pseudo » on the other side: the people who cannot be found

    @Test func aSimulatedPersonWhoCannotBeFoundByPseudoIsNotInTheSearch() async throws {
        let (device, _) = try await deviceWithProfile()
        let hidden = try #require(try demoFindability().first { !$0.byPseudo })

        let found = try await device.service.search(pseudoPrefix: String(hidden.pseudo.prefix(5)))

        #expect(!found.contains { $0.profile.id == hidden.id })
    }

    @Test func notBeingFoundByPseudoDoesNotHideMeFromTheNumber() async throws {
        let (device, _) = try await deviceWithProfile()
        let person = try #require(try await unknownPeople(of: device).first { !$0.byPseudo && $0.byPhone })

        try await device.service.requestFriend(.phone(person.number))

        #expect(try await isRequested(person.id, on: device))
    }

    @Test func notBeingFoundByNumberDoesNotHideFromThePseudo() async throws {
        let (device, _) = try await deviceWithProfile()
        let person = try #require(try await unknownPeople(of: device).first { !$0.byPhone && $0.byPseudo })

        let found = try await device.service.search(pseudoPrefix: String(person.pseudo.prefix(5)))

        #expect(found.contains { $0.profile.id == person.id })
    }
}
