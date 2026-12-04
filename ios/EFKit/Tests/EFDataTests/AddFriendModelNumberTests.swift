import Foundation
import Testing
import EFDomain
import EFData

// STORY-073, E19 segment « Numéro » (PRD FR-042; UX E19). Need: I type a number, or the iOS contact picker hands me
// one (CNContactPicker: the app gets that number only, no contacts permission); « Demander en ami » sends the
// request to that number, and the answer is ALWAYS « Si ce numéro a un compte, ta demande est partie. » : the app
// never says whether a number is registered, findable or blocked, and shows no person. French (`06…`, spaces, dots,
// dashes) and international numbers are normalised first; invalid input asks nothing; offline is refused.
// The picker is UI: it calls the same method with the string it picked, and never touches `ContactsSource`.
// Assumed API (AddFriendModel, see AddFriendModelPseudoTests.swift for `message`):
//   public enum NumberRequest: Equatable { case idle, invalid, sent, offline, failed }
//   public private(set) var numberRequest: NumberRequest
//   public static let numberSentText = "Si ce numéro a un compte, ta demande est partie."
//   public func requestFriend(number text: String) async   // `requestFriend(.phone(normalised))`

@MainActor
@Suite struct AddFriendModelNumberTests {
    @Test func aTypedNumberSendsTheRequestAndGivesTheFixedAnswer() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try #require(try await unknownPeople(of: device).first { $0.byPhone })
        let (model, _, _) = addFriendModel(device)

        await model.requestFriend(number: other.localWriting)

        #expect(model.numberRequest == .sent)
        #expect(AddFriendModel.numberSentText == "Si ce numéro a un compte, ta demande est partie.")
        #expect(try await isRequested(other.id, on: device))
    }

    @Test func theNumberIsNormalisedBeforeTheRequest() async throws {
        let (device, _) = try await deviceWithProfile()
        let target = try #require(try await unknownPeople(of: device).first { $0.byPhone })
        let local = target.localWriting
        let variants = [
            "+33 " + local.dropFirst(), local.replacingOccurrences(of: " ", with: "."),
            local.replacingOccurrences(of: " ", with: "-"), " " + local.replacingOccurrences(of: " ", with: "") + " "
        ]
        for text in variants {
            try await device.service.cancelRequest(to: target.id)
            let (model, _, _) = addFriendModel(device)

            await model.requestFriend(number: text)

            #expect(try await isRequested(target.id, on: device), "\(text)")
        }
    }

    @Test func anUnknownNumberGivesTheSameAnswerAndSendsNothing() async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, _, _) = addFriendModel(device)

        await model.requestFriend(number: "06 39 98 99 99")

        #expect(model.numberRequest == .sent)
        #expect(try await device.service.requests().sent.isEmpty)
    }

    @Test func someoneWhoChoseNotToBeFoundGivesTheSameAnswerAndIsNotAsked() async throws {
        let (device, _) = try await deviceWithProfile()
        let hidden = try #require(try await unknownPeople(of: device).first { !$0.byPhone })
        let (model, _, _) = addFriendModel(device)

        await model.requestFriend(number: hidden.localWriting)

        #expect(model.numberRequest == .sent)
        #expect(try await isRequested(hidden.id, on: device) == false)
    }

    @Test func aBlockedPersonGivesTheSameAnswerAndIsNotAsked() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try #require(try await unknownPeople(of: device).first { $0.byPhone })
        try await device.service.setBlocked(true, other.id)
        let (model, _, _) = addFriendModel(device)

        await model.requestFriend(number: other.localWriting)

        #expect(model.numberRequest == .sent)
        #expect(try await isRequested(other.id, on: device) == false)
    }

    @Test(arguments: ["", "abc", "06 12", "612345678"])
    func whatIsNotANumberIsInvalidAndAsksNothing(_ text: String) async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, network, _) = addFriendModel(device)
        network.isOffline = true   // would answer .offline if the service were asked

        await model.requestFriend(number: text)

        #expect(model.numberRequest == .invalid)
    }

    @Test func offlineTheRequestIsRefusedWithTheNetworkMessage() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try #require(try await unknownPeople(of: device).first { $0.byPhone })
        let (model, network, _) = addFriendModel(device)
        network.isOffline = true

        await model.requestFriend(number: other.localWriting)

        #expect(model.numberRequest == .offline)
        #expect(model.message == offlineText)
        #expect(try await isRequested(other.id, on: device) == false)
    }

    @Test func theContactPickerNeverReadsTheAddressBook() async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, _, contacts) = addFriendModel(device, contacts: FakeContacts(status: .notDetermined))

        await model.requestFriend(number: "06 39 98 10 00")

        #expect(contacts.requestCount == 0 && contacts.readCount == 0)
    }
}
