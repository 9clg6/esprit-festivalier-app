import Foundation
import Testing
import EFDomain
import EFData

// STORY-073, service level. Need: FR-041 (search at 3 characters, 20 results, blocked never shown, « On peut me
// trouver par mon pseudo »), FR-042 (one answer per number, only if the person chose to be found by number),
// « Retrouver mes contacts » (compare a list of numbers with people findable by number; nothing kept; nobody asked).
// Assumed API and data: see AddFriendSupport.swift.

@Suite struct MockSocialServiceFindByNumberTests {
    // MARK: One number

    @Test func aNumberOfSomeoneFindableGivesThatPerson() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try #require(try await unknownPeople(of: device).first { $0.byPhone })

        let found = try await device.service.person(phone: other.number)

        #expect(found?.profile.id == other.id)
        #expect(found?.relation == Relation.none)
    }

    @Test func aNumberNobodyHasGivesNobody() async throws {
        let (device, _) = try await deviceWithProfile()
        let unknown = try #require(PhoneNumber("06 39 98 99 99"))

        #expect(try await device.service.person(phone: unknown) == nil)
    }

    @Test func someoneWhoCannotBeFoundByNumberGivesTheSameAnswerAsAnUnknownNumber() async throws {
        let (device, _) = try await deviceWithProfile()
        let hidden = try #require(try await unknownPeople(of: device).first { !$0.byPhone })

        #expect(try await device.service.person(phone: hidden.number) == nil)
    }

    @Test func aBlockedPersonIsNotFoundByNumber() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try #require(try await unknownPeople(of: device).first { $0.byPhone })
        try await device.service.setBlocked(true, other.id)

        #expect(try await device.service.person(phone: other.number) == nil)
    }

    @Test func aFriendFoundByNumberShowsAsFriend() async throws {
        let (device, _) = try await deviceWithProfile()
        let friendID = try #require(try await device.service.friends().first).profile.id
        let friend = try #require(try demoFindability().first { $0.id == friendID && $0.byPhone })

        #expect(try await device.service.person(phone: friend.number)?.relation == .friend)
    }

    @Test func lookingAtANumberSendsNoRequest() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try #require(try await unknownPeople(of: device).first { $0.byPhone })

        _ = try await device.service.person(phone: other.number)

        #expect(try await isRequested(other.id, on: device) == false)
    }

    @Test func signedOutThereIsNoAnswer() async throws {
        let device = signedOutDevice()
        let number = try #require(PhoneNumber("06 39 98 10 00"))

        #expect(await socialError { try await device.service.person(phone: number) } == .signedOut)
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
        _ = try await device.service.person(phone: unknown)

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

        #expect(try await device.service.person(phone: person.number)?.profile.id == person.id)
    }

    @Test func notBeingFoundByNumberDoesNotHideFromThePseudo() async throws {
        let (device, _) = try await deviceWithProfile()
        let person = try #require(try await unknownPeople(of: device).first { !$0.byPhone && $0.byPseudo })

        let found = try await device.service.search(pseudoPrefix: String(person.pseudo.prefix(5)))

        #expect(found.contains { $0.profile.id == person.id })
    }
}
