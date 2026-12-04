import Foundation
import Testing
import EFDomain
import EFData

// STORY-073, « Retrouver mes contacts » (decision of Clément, 2026-12-04; Apple 5.1.2).
// Need: with the user's Contacts permission (opt-in, an explicit button, never on launch) the app compares the numbers
// of the address book with people who allow being found by number, and lists the matches with « Demander ».
// No contact base is kept (only numbers go to the matching call, nothing stored), nobody is messaged automatically,
// no « tout ajouter ». Permission states: not asked, denied (explain + Réglages), limited (iOS 18), no match.
// Assumed API (AddFriendModel, with ContactsSource and ContactsAccess of AddFriendSupport.swift):
//   public enum ContactsMatch: Equatable { case notAsked, denied, results([Row]), noMatch, offline, failed }
//   public private(set) var contacts: ContactsMatch      // .notAsked until the button is used
//   public private(set) var contactsAreLimited: Bool     // iOS 18 « limited »: only the shared contacts are compared
//   public static let contactsDeniedExplanation: String  // says what to do, mentions « Réglages »
//   public func refreshContactsAccess()                   // reads `access()` only: never prompts, never reads numbers;
//                                                         // denied -> .denied; granted again (back from Réglages)
//                                                         // after .denied -> .notAsked, never an automatic read
//   public func findContacts() async                      // « Retrouver mes contacts »: asks only if .notDetermined,
//                                                         // then reads the numbers, drops the invalid and the doubles,
//                                                         // sends the E.164 numbers once to `matchNumbers`
//   public func addContact(_ person: Person) async       // sends `.contact(id)`, the row shows « Demande envoyée »
// There is no add-all method.

@MainActor
@Suite struct AddFriendModelContactsTests {
    private func rows(_ model: AddFriendModel) -> [AddFriendModel.Row] {
        if case .results(let rows) = model.contacts { rows } else { [] }
    }

    private func book(of people: [DemoFindability]) -> [String] { people.map(\.localWriting) }

    // MARK: Never without the button

    @Test func theAddressBookIsNeverTouchedBeforeTheButton() async throws {
        let (device, _) = try await deviceWithProfile()
        let contacts = FakeContacts(status: .notDetermined, numbers: ["06 39 98 10 00"])
        let (model, _, _) = addFriendModel(device, contacts: contacts)

        model.refreshContactsAccess()
        await model.search(pseudo: "lea")
        await model.requestFriend(number: "06 39 98 10 00")

        #expect(contacts.requestCount == 0 && contacts.readCount == 0)
        #expect(model.contacts == .notAsked)
    }

    // MARK: Permission

    @Test func theFirstTapAsksThePermissionThenListsTheMatches() async throws {
        let (device, _) = try await deviceWithProfile()
        let people = try await unknownPeople(of: device).filter(\.byPhone)
        let contacts = FakeContacts(status: .notDetermined, answer: .authorized, numbers: book(of: Array(people.prefix(2))))
        let (model, _, _) = addFriendModel(device, contacts: contacts)

        await model.findContacts()

        #expect(contacts.requestCount == 1)
        #expect(rows(model).map(\.person.profile.id) == people.prefix(2).map(\.id))
        #expect(rows(model).allSatisfy { $0.state == .add })
        #expect(!model.contactsAreLimited)
    }

    @Test func refusingThePromptReadsNothingAndExplains() async throws {
        let (device, _) = try await deviceWithProfile()
        let contacts = FakeContacts(status: .notDetermined, answer: .denied, numbers: ["06 39 98 10 00"])
        let (model, _, _) = addFriendModel(device, contacts: contacts)

        await model.findContacts()

        #expect(model.contacts == .denied)
        #expect(contacts.readCount == 0)
        #expect(AddFriendModel.contactsDeniedExplanation.contains("Réglages"))
    }

    @Test func aDeniedPermissionIsNotAskedAgainAndExplains() async throws {
        let (device, _) = try await deviceWithProfile()
        let contacts = FakeContacts(status: .denied, numbers: ["06 39 98 10 00"])
        let (model, _, _) = addFriendModel(device, contacts: contacts)

        model.refreshContactsAccess()
        #expect(model.contacts == .denied)
        await model.findContacts()

        #expect(model.contacts == .denied)
        #expect(contacts.requestCount == 0 && contacts.readCount == 0)
    }

    @Test func aRestrictedPermissionIsExplainedLikeADeniedOne() async throws {
        let (device, _) = try await deviceWithProfile()
        let contacts = FakeContacts(status: .restricted, numbers: ["06 39 98 10 00"])
        let (model, _, _) = addFriendModel(device, contacts: contacts)

        await model.findContacts()

        #expect(model.contacts == .denied)
        #expect(contacts.requestCount == 0 && contacts.readCount == 0)
    }

    @Test func backFromRéglagesWithTheAccessGrantedTheButtonIsReadyButNothingIsRead() async throws {
        let (device, _) = try await deviceWithProfile()
        let contacts = FakeContacts(status: .denied, numbers: ["06 39 98 10 00"])
        let (model, _, _) = addFriendModel(device, contacts: contacts)
        model.refreshContactsAccess()
        contacts.setStatus(.authorized)

        model.refreshContactsAccess()

        #expect(model.contacts == .notAsked)
        #expect(contacts.readCount == 0)
    }

    @Test func limitedAccessComparesTheSharedContactsAndSaysSo() async throws {
        let (device, _) = try await deviceWithProfile()
        let people = try await unknownPeople(of: device).filter(\.byPhone)
        let contacts = FakeContacts(status: .limited, numbers: book(of: Array(people.prefix(1))))
        let (model, _, _) = addFriendModel(device, contacts: contacts)

        await model.findContacts()

        #expect(contacts.requestCount == 0)
        #expect(rows(model).map(\.person.profile.id) == [people[0].id])
        #expect(model.contactsAreLimited)
    }

    // MARK: Matching

    @Test func noMatchIsItsOwnState() async throws {
        let (device, _) = try await deviceWithProfile()
        let contacts = FakeContacts(status: .authorized, numbers: ["06 39 98 99 99", "07 00 00 00 01"])
        let (model, _, _) = addFriendModel(device, contacts: contacts)

        await model.findContacts()

        #expect(model.contacts == .noMatch)
    }

    @Test func anEmptyAddressBookIsNoMatchAndSendsNothing() async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, network, _) = addFriendModel(device, contacts: FakeContacts(status: .authorized, numbers: []))

        await model.findContacts()

        #expect(model.contacts == .noMatch)
        #expect(network.numbersSentForMatching.isEmpty)
    }

    @Test func onlyNormalisedDistinctNumbersLeaveTheDevice() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try #require(try await unknownPeople(of: device).first { $0.byPhone })
        let writtenTwice = [other.localWriting, other.phone, other.localWriting.replacingOccurrences(of: " ", with: "")]
        let contacts = FakeContacts(status: .authorized, numbers: writtenTwice + ["not a number", "", "06 12"])
        let (model, network, _) = addFriendModel(device, contacts: contacts)

        await model.findContacts()

        #expect(network.numbersSentForMatching == [[other.number]])
    }

    @Test func peopleWhoCannotBeFoundByNumberAndBlockedPeopleAreNotListed() async throws {
        let (device, _) = try await deviceWithProfile()
        let people = try await unknownPeople(of: device)
        let hidden = try #require(people.first { !$0.byPhone })
        let blocked = try #require(people.first { $0.byPhone })
        try await device.service.setBlocked(true, blocked.id)
        let contacts = FakeContacts(status: .authorized, numbers: book(of: [hidden, blocked]))
        let (model, _, _) = addFriendModel(device, contacts: contacts)

        await model.findContacts()

        #expect(model.contacts == .noMatch)
    }

    @Test func aFriendInTheAddressBookShowsAsFriend() async throws {
        let (device, _) = try await deviceWithProfile()
        let friendID = try #require(try await device.service.friends().first).profile.id
        let friend = try #require(try demoFindability().first { $0.id == friendID && $0.byPhone })
        let (model, _, _) = addFriendModel(
            device, contacts: FakeContacts(status: .authorized, numbers: [friend.localWriting]))

        await model.findContacts()

        #expect(rows(model).map(\.state) == [.friend])
    }

    // MARK: Nobody is messaged, nothing is kept

    @Test func listingTheMatchesSendsNoRequestAtAll() async throws {
        let (device, _) = try await deviceWithProfile()
        let people = try await unknownPeople(of: device).filter(\.byPhone)
        let (model, _, _) = addFriendModel(
            device, contacts: FakeContacts(status: .authorized, numbers: book(of: people)))
        let friendsBefore = try await device.service.friends().map(\.profile.id)

        await model.findContacts()
        letTheFriendsAnswer(device)

        #expect(!rows(model).isEmpty)
        #expect(try await device.service.requests().sent.isEmpty)
        #expect(try await device.service.friends().map(\.profile.id) == friendsBefore)
    }

    @Test func aContactRequestIsRefusedForSomeoneWhoCannotBeFoundByNumber() async throws {
        let (device, _) = try await deviceWithProfile()
        let hidden = try #require(try await unknownPeople(of: device).first { !$0.byPhone })

        let service = device.service
        let id = hidden.id

        #expect(await socialError { @Sendable in try await service.requestFriend(.contact(id)) } == .unknownCode)
        #expect(try await device.service.requests().sent.isEmpty)
    }

    @Test func addingOneMatchRequestsThatPersonOnly() async throws {
        let (device, _) = try await deviceWithProfile()
        let people = try await unknownPeople(of: device).filter(\.byPhone)
        try #require(people.count >= 2)
        let (model, _, _) = addFriendModel(
            device, contacts: FakeContacts(status: .authorized, numbers: book(of: people)))
        await model.findContacts()
        let chosen = try #require(rows(model).first).person

        await model.addContact(chosen)

        #expect(try await device.service.requests().sent.map(\.profile.id) == [chosen.profile.id])
        #expect(rows(model).first?.state == .requestSent)
        #expect(rows(model).dropFirst().allSatisfy { $0.state == .add })
    }

    @Test func theAddressBookLeavesNoTraceOnTheDevice() async throws {
        let (device, _) = try await deviceWithProfile()
        let people = try await unknownPeople(of: device).filter(\.byPhone)
        let numbers = book(of: people) + ["06 39 98 99 99"]
        let (model, _, _) = addFriendModel(device, contacts: FakeContacts(status: .authorized, numbers: numbers))

        await model.findContacts()

        let kept = everythingKept(in: device)
        #expect(!kept.contains("+33639989999") && !kept.contains("06 39 98 99 99"))
        #expect(people.allSatisfy { !kept.contains($0.phone) && !kept.contains($0.localWriting) })
    }

    // MARK: Failures

    @Test func offlineSaysSoAndOffersToTryAgain() async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, network, _) = addFriendModel(
            device, contacts: FakeContacts(status: .authorized, numbers: ["06 39 98 10 00"]))
        network.isOffline = true

        await model.findContacts()
        #expect(model.contacts == .offline)
        #expect(model.message == offlineText)

        network.isOffline = false
        await model.findContacts()
        #expect(model.contacts != .offline)
    }

    @Test func anUnreadableAddressBookFailsWithoutCrashing() async throws {
        let (device, _) = try await deviceWithProfile()
        let contacts = FakeContacts(status: .authorized, numbers: ["06 39 98 10 00"])
        contacts.failReading()
        let (model, network, _) = addFriendModel(device, contacts: contacts)

        await model.findContacts()

        #expect(model.contacts == .failed)
        #expect(network.numbersSentForMatching.isEmpty)
    }

    @Test func aLongAddressBookIsAnsweredOnce() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try #require(try await unknownPeople(of: device).first { $0.byPhone })
        let many = (0..<3000).map { "06 40 \(String(format: "%02d", $0 / 100 % 100)) \(String(format: "%02d", $0 % 100)) 00" }
        let contacts = FakeContacts(status: .authorized, numbers: many + [other.localWriting])
        let (model, network, _) = addFriendModel(device, contacts: contacts)

        await model.findContacts()

        #expect(network.numbersSentForMatching.count == 1)
        #expect(rows(model).map(\.person.profile.id) == [other.id])
    }
}
