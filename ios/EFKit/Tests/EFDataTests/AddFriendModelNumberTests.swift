import Foundation
import Testing
import EFDomain
import EFData

// STORY-073, E19 segment « Numéro » (PRD FR-042; UX E19). Need: I type a number, or the iOS contact picker hands me
// one (CNContactPicker: the app gets that number only, no contacts permission); one answer: the matching person if
// they chose to be found by number, else « Personne avec ce numéro »; French (`06…`, spaces, dots) and international
// numbers are normalised first; offline: « Pas de réseau. Réessaie plus tard. ».
// The picker is UI: it calls the same `lookUp(number:)` with the string it picked, and never touches `ContactsSource`.
// Assumed API (AddFriendModel, see AddFriendModelPseudoTests.swift for RowState, Row, add, message):
//   public enum NumberSearch: Equatable { case idle, invalid, found(Row), nobody, offline, failed }
//   public private(set) var numberSearch: NumberSearch
//   public static let nobodyWithThisNumber = "Personne avec ce numéro"   // what the screen says for .nobody
//   public func lookUp(number text: String) async   // text not a number: .invalid, nothing is asked of the service

@MainActor
@Suite struct AddFriendModelNumberTests {
    private func person(_ model: AddFriendModel) -> AddFriendModel.Row? {
        if case .found(let row) = model.numberSearch { row } else { nil }
    }

    @Test func aTypedNumberOfSomeoneFindableAnswersWithThatPerson() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try #require(try await unknownPeople(of: device).first { $0.byPhone })
        let (model, _, _) = addFriendModel(device)

        await model.lookUp(number: other.localWriting)

        #expect(person(model)?.person.profile.id == other.id)
        #expect(person(model)?.state == .add)
    }

    @Test func theNumberIsNormalisedBeforeTheLookup() async throws {
        let (device, _) = try await deviceWithProfile()
        let target = try #require(try await unknownPeople(of: device).first { $0.byPhone })
        let local = target.localWriting
        let variants = [
            "+33 " + local.dropFirst(),
            local.replacingOccurrences(of: " ", with: "."), local.replacingOccurrences(of: " ", with: "-"),
            " " + local.replacingOccurrences(of: " ", with: "") + " "
        ]
        for text in variants {
            let (model, _, _) = addFriendModel(device)

            await model.lookUp(number: text)

            #expect(person(model)?.person.profile.id == target.id, "\(text)")
        }
    }

    @Test func aNumberNobodyHasAnswersNobody() async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, _, _) = addFriendModel(device)

        await model.lookUp(number: "06 39 98 99 99")

        #expect(model.numberSearch == .nobody)
        #expect(AddFriendModel.nobodyWithThisNumber == "Personne avec ce numéro")
    }

    @Test func someoneWhoChoseNotToBeFoundAnswersLikeNobody() async throws {
        let (device, _) = try await deviceWithProfile()
        let hidden = try #require(try await unknownPeople(of: device).first { !$0.byPhone })
        let (model, _, _) = addFriendModel(device)

        await model.lookUp(number: hidden.localWriting)

        #expect(model.numberSearch == .nobody)
    }

    @Test func aBlockedPersonAnswersLikeNobody() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try #require(try await unknownPeople(of: device).first { $0.byPhone })
        try await device.service.setBlocked(true, other.id)
        let (model, _, _) = addFriendModel(device)

        await model.lookUp(number: other.localWriting)

        #expect(model.numberSearch == .nobody)
    }

    @Test func aFriendFoundByNumberShowsAsFriend() async throws {
        let (device, _) = try await deviceWithProfile()
        let friendID = try #require(try await device.service.friends().first).profile.id
        let friend = try #require(try demoFindability().first { $0.id == friendID && $0.byPhone })
        let (model, _, _) = addFriendModel(device)

        await model.lookUp(number: friend.localWriting)

        #expect(person(model)?.state == .friend)
    }

    @Test(arguments: ["", "abc", "06 12", "612345678"])
    func whatIsNotANumberIsInvalidAndAsksNothing(_ text: String) async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, network, _) = addFriendModel(device)
        network.isOffline = true   // would answer .offline if the service were asked

        await model.lookUp(number: text)

        #expect(model.numberSearch == .invalid)
    }

    @Test func offlineTheAnswerIsTheNetworkMessage() async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, network, _) = addFriendModel(device)
        network.isOffline = true

        await model.lookUp(number: "06 39 98 10 00")

        #expect(model.numberSearch == .offline)
        #expect(model.message == offlineText)
    }

    @Test func aNewLookupReplacesTheLastAnswer() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try #require(try await unknownPeople(of: device).first { $0.byPhone })
        let (model, _, _) = addFriendModel(device)
        await model.lookUp(number: other.localWriting)

        await model.lookUp(number: "06 39 98 99 99")

        #expect(model.numberSearch == .nobody)
    }

    @Test func addingThePersonFoundSendsTheRequestOnlyToThem() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try #require(try await unknownPeople(of: device).first { $0.byPhone })
        let (model, _, _) = addFriendModel(device)
        await model.lookUp(number: other.localWriting)
        let found = try #require(person(model)).person

        await model.add(found)

        #expect(person(model)?.state == .requestSent)
        #expect(try await device.service.requests().sent.map(\.profile.id) == [other.id])
    }

    @Test func theContactPickerNeverReadsTheAddressBook() async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, _, contacts) = addFriendModel(device, contacts: FakeContacts(status: .notDetermined))

        await model.lookUp(number: "06 39 98 10 00")

        #expect(contacts.requestCount == 0 && contacts.readCount == 0)
    }
}
