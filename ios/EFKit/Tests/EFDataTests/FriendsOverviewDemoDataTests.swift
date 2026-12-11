import Foundation
import Testing
import EFDomain
import EFData

// Friends tab, variant B: the demo must show « On y va ensemble » (Clément, 2026-12-11).
// Demo scenario of a new profile: friends Léa, Tom and Noah (demo-user-01, -02, -04). Léa goes to Hellfest and
// Vieilles Charrues, Tom to Vieilles Charrues and Francofolies, Noah to Francofolies and Eurockéennes; all in
// summer 2027 in the bundled catalogue. So going to Hellfest alone must give the carousel one card, « Léa et toi ».
// Read through the public service and catalogue, as the screen does.

private let paris: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    calendar.locale = Locale(identifier: "fr_FR")
    return calendar
}()

private let december = try! Date("2026-12-11T12:00:00+01:00", strategy: .iso8601)

private func demoOverview(going: [Festival.ID]) async throws -> FriendsOverview {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let auth = try await signedInAuth(in: directory)
    let service = makeSocial(in: directory, auth: auth)
    _ = try await service.saveProfile(pseudo: Pseudo("clem")!, displayName: "Clément")
    for id in going { try await service.setGoing(true, festival: id) }
    let friends = try await service.friends().map(\.profile)
    var theirs: [SocialProfile.ID: [Festival.ID]] = [:]
    for friend in friends { theirs[friend.id] = try await service.festivals(of: friend.id) }
    let catalog = try await MockFestivalSource().festivals(updatedSince: nil)
    return FriendsOverview(
        friends: friends, festivalIDs: theirs, myGoing: Set(going), catalog: catalog, now: december,
        calendar: paris)
}

@Suite struct FriendsOverviewDemoDataTests {
    @Test func goingToHellfestGivesOneCardWithLea() async throws {
        let result = try await demoOverview(going: ["hellfest"])

        #expect(result.together.map(\.festival.id) == ["hellfest"])
        #expect(result.together.first?.text == "Léa et toi")
    }

    @Test func goingToHellfestAndVieillesCharruesGivesTwoCardsInDateOrder() async throws {
        let result = try await demoOverview(going: ["vieilles-charrues", "hellfest"])

        #expect(result.together.map(\.festival.id) == ["hellfest", "vieilles-charrues"])
        #expect(result.together.last?.text == "Léa, Tom et toi")
    }

    @Test func notGoingAnywhereHidesTheSectionButKeepsThreeRows() async throws {
        let result = try await demoOverview(going: [])

        #expect(result.together.isEmpty)
        #expect(result.friendsTitle == "Mes amis (3)")
        #expect(result.rows.map(\.friend.displayName).sorted() == ["Léa", "Noah", "Tom"])
    }

    @Test func leaGoesToTwoSummerFestivalsInTheDemo() async throws {
        let result = try await demoOverview(going: [])

        let row = try #require(result.rows.first { $0.friend.displayName == "Léa" })
        #expect(row.line == "2 festivals cet été · Rock / Metal")
    }
}
