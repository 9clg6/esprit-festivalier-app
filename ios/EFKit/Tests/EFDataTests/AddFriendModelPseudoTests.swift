import Foundation
import Testing
import EFDomain
import EFData

// STORY-073, E19 segment « Pseudo » (PRD FR-041; UX E19; Clément's wording of 2026-12-04).
// Need: the search starts at 3 characters; each row shows its state: « Amis », « Demande envoyée », « T'a demandé »,
// « Demander »; a blocked person and I never show; no result: « Aucun résultat »; offline: « Pas de réseau. Réessaie
// plus tard. » (UX E19 says « Demander » where Clément says « Demander »: the label follows Clément, see report).
// Assumed API (EFData; helpers in AddFriendSupport.swift):
//   @MainActor @Observable public final class AddFriendModel {
//     public init(service: any SocialService, contacts: any ContactsSource, isDemo: Bool)
//     public enum RowState: Equatable { case add, requestSent, friend, requestedYou
//         public var label: String }               // « Demander », « Demande envoyée », « Amis », « T'a demandé »
//     public struct Row: Equatable { public let person: Person; public let state: RowState }
//     public enum PseudoSearch: Equatable { case idle, results([Row]), empty(query: String), offline, failed }
//     public private(set) var pseudoSearch: PseudoSearch
//     public private(set) var message: String?     // offline text, or the failure of an action
//     public func search(pseudo text: String) async // trims, drops a leading « @ », folds case; < 3 characters: .idle
//     public func add(_ person: Person) async       // « Demander »: sends the request, the row shows « Demande envoyée »
//   }

@MainActor
@Suite struct AddFriendModelPseudoTests {
    private func rows(_ model: AddFriendModel) -> [AddFriendModel.Row] {
        if case .results(let rows) = model.pseudoSearch { rows } else { [] }
    }

    @Test func nothingIsSearchedBeforeThreeCharacters() async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, _, _) = addFriendModel(device)

        await model.search(pseudo: "le")

        #expect(model.pseudoSearch == .idle)
    }

    @Test func atThreeCharactersThePeopleWhosePseudoStartsThatWayAreListed() async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, _, _) = addFriendModel(device)

        await model.search(pseudo: "lea")

        #expect(rows(model).map(\.person.profile.pseudo.value).contains("lea_rock"))
        #expect(rows(model).allSatisfy { $0.person.profile.pseudo.value.hasPrefix("lea") })
    }

    @Test func backToTwoCharactersTheResultsGoAway() async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, _, _) = addFriendModel(device)
        await model.search(pseudo: "lea")

        await model.search(pseudo: "le")

        #expect(model.pseudoSearch == .idle)
    }

    @Test func anAtSignCapitalsAndSpacesAroundAreIgnored() async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, _, _) = addFriendModel(device)

        await model.search(pseudo: "  @LEA ")

        #expect(rows(model).map(\.person.profile.pseudo.value).contains("lea_rock"))
    }

    @Test func aRowOfSomeoneIKnowNotYetOffersToAddThem() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        let (model, _, _) = addFriendModel(device)

        await model.search(pseudo: other.pseudo)

        let row = try #require(rows(model).first { $0.person.profile.id == other.id })
        #expect(row.state == .add)
        #expect(row.state.label == "Demander")
    }

    @Test func aFriendShowsAsFriend() async throws {
        let (device, _) = try await deviceWithProfile()
        let friend = try #require(try await device.service.friends().first).profile
        let (model, _, _) = addFriendModel(device)

        await model.search(pseudo: friend.pseudo.value)

        let row = try #require(rows(model).first { $0.person.profile.id == friend.id })
        #expect(row.state == .friend)
        #expect(row.state.label == "Amis")
    }

    @Test func someoneIAskedShowsRequestSent() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: false)
        try await device.service.requestFriend(.pseudo(try pseudo(other.pseudo)))
        let (model, _, _) = addFriendModel(device)

        await model.search(pseudo: other.pseudo)

        let row = try #require(rows(model).first { $0.person.profile.id == other.id })
        #expect(row.state == .requestSent)
        #expect(row.state.label == "Demande envoyée")
    }

    @Test func someoneWhoAskedMeShowsThatTheyAskedMe() async throws {
        let (device, _) = try await deviceWithProfile()
        let asker = try #require(try await device.service.requests().received.first).from
        let (model, _, _) = addFriendModel(device)

        await model.search(pseudo: asker.pseudo.value)

        let row = try #require(rows(model).first { $0.person.profile.id == asker.id })
        #expect(row.state == .requestedYou)
        #expect(row.state.label == "T'a demandé")
    }

    @Test func aBlockedPersonNeverShows() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        try await device.service.setBlocked(true, other.id)
        let (model, _, _) = addFriendModel(device)

        await model.search(pseudo: other.pseudo)

        #expect(!rows(model).contains { $0.person.profile.id == other.id })
    }

    @Test func iNeverShowToMyself() async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, _, _) = addFriendModel(device)

        await model.search(pseudo: myPseudo)

        #expect(!rows(model).contains { $0.person.profile.pseudo.value == myPseudo })
    }

    @Test func aPersonWhoCannotBeFoundByPseudoNeverShows() async throws {
        let (device, _) = try await deviceWithProfile()
        let hidden = try #require(try demoFindability().first { !$0.byPseudo })
        let (model, _, _) = addFriendModel(device)

        await model.search(pseudo: String(hidden.pseudo.prefix(5)))

        #expect(!rows(model).contains { $0.person.profile.id == hidden.id })
    }

    @Test func nobodyGivesAnEmptyResultThatNamesTheQuery() async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, _, _) = addFriendModel(device)

        await model.search(pseudo: "Xyz")

        #expect(model.pseudoSearch == .empty(query: "xyz"))
    }

    @Test func offlineTheSearchSaysSoAndKeepsNothingElse() async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, network, _) = addFriendModel(device)
        network.isOffline = true

        await model.search(pseudo: "lea")

        #expect(model.pseudoSearch == .offline)
        #expect(model.message == offlineText)
    }

    @Test func backOnlineANewSearchWorks() async throws {
        let (device, _) = try await deviceWithProfile()
        let (model, network, _) = addFriendModel(device)
        network.isOffline = true
        await model.search(pseudo: "lea")
        network.isOffline = false

        await model.search(pseudo: "lea")

        #expect(!rows(model).isEmpty)
        #expect(model.message == nil)
    }

    // MARK: « Demander »

    @Test func addingSendsTheRequestAndTheRowShowsRequestSent() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: false)
        let (model, _, _) = addFriendModel(device)
        await model.search(pseudo: other.pseudo)
        let person = try #require(rows(model).first { $0.person.profile.id == other.id }).person

        await model.add(person)

        #expect(try await isRequested(other.id, on: device))
        #expect(rows(model).first { $0.person.profile.id == other.id }?.state == .requestSent)
    }

    @Test func addingOfflineSendsNothingAndSaysSo() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: false)
        let (model, network, _) = addFriendModel(device)
        await model.search(pseudo: other.pseudo)
        let person = try #require(rows(model).first { $0.person.profile.id == other.id }).person
        network.isOffline = true

        await model.add(person)

        #expect(try await isRequested(other.id, on: device) == false)
        #expect(rows(model).first { $0.person.profile.id == other.id }?.state == .add)
        #expect(model.message == offlineText)
    }
}
