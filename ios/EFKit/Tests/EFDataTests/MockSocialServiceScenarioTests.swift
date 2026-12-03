import Foundation
import Testing
import EFDomain
import EFData

// STORY-069, scenario and simulated answers. ADR-008 §5: "3 amis, 1 demande reçue" at profile creation;
// a request to a simulated person is answered once the injected clock passes `sentAt + answerDelay`,
// at the next read, with the fixed `acceptsRequests` of `social-demo.json`; nothing random; "un autre
// compte se connecte: social.json repart du scénario; going.json reste". Rule 12: without a session
// the calls that need an account say `signedOut`; with a session but no profile, `noProfile`.

@Suite struct MockSocialServiceScenarioTests {
    // MARK: Scenario

    @Test func creatingAProfileGivesThreeSimulatedFriends() async throws {
        let (device, _) = try await deviceWithProfile()
        let demoIDs = Set(try demoPeople().map(\.id))

        let friends = try await device.service.friends()

        #expect(friends.count == 3)
        #expect(friends.allSatisfy { demoIDs.contains($0.profile.id) })
    }

    @Test func creatingAProfileGivesOneReceivedRequestFromAnotherSimulatedPerson() async throws {
        let (device, _) = try await deviceWithProfile()
        let demoIDs = Set(try demoPeople().map(\.id))
        let friendIDs = Set(try await device.service.friends().map(\.profile.id))

        let requests = try await device.service.requests()

        #expect(requests.received.count == 1)
        #expect(requests.sent.isEmpty)
        let from = try #require(requests.received.first).from.id
        #expect(demoIDs.contains(from))
        #expect(!friendIDs.contains(from))
    }

    @Test func theScenarioIsTheSameForTheSameAccountOnAnotherDevice() async throws {
        let (first, _) = try await deviceWithProfile()
        let (second, _) = try await deviceWithProfile()

        #expect(try await first.service.friends().map(\.profile.id) == second.service.friends().map(\.profile.id))
        #expect(
            try await first.service.requests().received.map(\.from.id)
                == second.service.requests().received.map(\.from.id))
    }

    @Test func savingTheProfileAgainDoesNotBringBackARemovedFriend() async throws {
        let (device, _) = try await deviceWithProfile()
        let friend = try #require(try await device.service.friends().first).profile
        try await device.service.removeFriend(friend.id)

        _ = try await device.service.saveProfile(pseudo: try pseudo(myPseudo), displayName: "Léa B.")

        #expect(try await device.service.friends().count == 2)
        #expect(try await !isFriend(friend.id, on: device))
    }

    @Test func aFriendShowsTheUpcomingFestivalsWhereTheyGo() async throws {
        let (device, _) = try await deviceWithProfile()
        let demo = try demoPeople()

        for friend in try await device.service.friends() {
            let expected = try #require(demo.first { $0.id == friend.profile.id }).festivals
            #expect(Set(try await device.service.festivals(of: friend.profile.id)) == Set(expected))
        }
    }

    @Test func theFestivalsOfSomeoneWhoIsNotMyFriendAreNotShown() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)

        #expect(await socialError { try await device.service.festivals(of: other.id) } == .notFriends)
    }

    // MARK: Simulated answers

    @Test func aPersonWhoAcceptsBecomesAFriendOnceTheDelayHasPassed() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        try await device.service.requestFriend(.code(other.friendCode))

        letTheFriendsAnswer(device)

        #expect(try await isFriend(other.id, on: device))
        #expect(try await !isRequested(other.id, on: device))
        #expect(try await device.service.person(code: other.friendCode).relation == .friend)
    }

    @Test func noAnswerComesBeforeTheDelayHasPassed() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        try await device.service.requestFriend(.code(other.friendCode))

        device.clock.advance(by: demoAnswerDelay - 1)

        #expect(try await !isFriend(other.id, on: device))
        #expect(try await isRequested(other.id, on: device))
    }

    @Test func theAnswerComesLaterWhenTheClockMovesOnInTwoSteps() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        try await device.service.requestFriend(.code(other.friendCode))
        device.clock.advance(by: demoAnswerDelay - 1)
        #expect(try await !isFriend(other.id, on: device))

        device.clock.advance(by: 2)

        #expect(try await isFriend(other.id, on: device))
    }

    @Test func aPersonWhoRefusesNeverAnswersAndStaysSent() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: false)
        try await device.service.requestFriend(.code(other.friendCode))

        device.clock.advance(by: demoAnswerDelay * 100)

        #expect(try await !isFriend(other.id, on: device))
        #expect(try await isRequested(other.id, on: device))
        #expect(try await device.service.friends().count == 3)
    }

    @Test func theAnswerIsTheSameAfterARelaunch() async throws {
        let (device, _) = try await deviceWithProfile()
        let other = try await stranger(of: device, accepting: true)
        try await device.service.requestFriend(.code(other.friendCode))

        let relaunched = device.relaunched()
        letTheFriendsAnswer(relaunched)

        #expect(try await isFriend(other.id, on: relaunched))
    }

    @Test func friendsAndRequestsSurviveARelaunch() async throws {
        let (device, _) = try await deviceWithProfile()
        let friend = try #require(try await device.service.friends().first).profile
        try await device.service.removeFriend(friend.id)
        let other = try await stranger(of: device, accepting: false)
        try await device.service.requestFriend(.code(other.friendCode))

        let relaunched = device.relaunched()

        #expect(try await relaunched.service.friends().count == 2)
        #expect(try await isRequested(other.id, on: relaunched))
    }

    // MARK: No session, no profile, another account

    @Test func withoutASessionEveryCallThatNeedsAnAccountSaysSignedOut() async throws {
        let service = signedOutDevice().service
        let phone = try #require(PhoneNumber("06 39 98 00 00"))
        let calls: [(String, () async throws -> Void)] = [
            ("saveProfile", { _ = try await service.saveProfile(pseudo: try pseudo("lea.demo"), displayName: "Léa") }),
            ("setFindableByPseudo", { _ = try await service.setFindableByPseudo(false) }),
            ("resetFriendCode", { _ = try await service.resetFriendCode() }),
            ("sendPhoneCode", { try await service.sendPhoneCode(to: phone) }),
            ("verifyPhone", { _ = try await service.verifyPhone(phone, code: demoEmailCode) }),
            ("removePhone", { _ = try await service.removePhone() }),
            ("friends", { _ = try await service.friends() }),
            ("requests", { _ = try await service.requests() }),
            ("search", { _ = try await service.search(pseudoPrefix: "lea") }),
            ("person", { _ = try await service.person(code: "DEMO0001") }),
            ("requestFriend", { try await service.requestFriend(.code("DEMO0001")) }),
            ("answer", { try await service.answer(request: "any", accept: true) }),
            ("cancelRequest", { try await service.cancelRequest(to: "demo-user-01") }),
            ("removeFriend", { try await service.removeFriend("demo-user-01") }),
            ("festivals", { _ = try await service.festivals(of: "demo-user-01") }),
            ("blocked", { _ = try await service.blocked() }),
            ("setBlocked", { try await service.setBlocked(true, "demo-user-01") }),
            ("report", { try await service.report("demo-user-01", reason: .other) })
        ]

        for (name, call) in calls {
            #expect(await socialError(call) == .signedOut, "\(name) does not say signedOut")
        }
    }

    @Test func goingStillWorksWithoutASession() async throws {
        let service = signedOutDevice().service

        try await service.setGoing(true, festival: "hellfest")

        #expect(try await service.going().map(\.festivalId) == ["hellfest"])
    }

    @Test func signedInWithoutAProfileTheFriendCallsSayNoProfile() async throws {
        let service = try await signedInDevice().service

        #expect(await socialError { try await service.friends() } == .noProfile)
        #expect(await socialError { try await service.requests() } == .noProfile)
        #expect(await socialError { try await service.search(pseudoPrefix: "lea") } == .noProfile)
        #expect(await socialError { try await service.requestFriend(.code("DEMO0001")) } == .noProfile)
        #expect(await socialError { try await service.blocked() } == .noProfile)
    }

    @Test func afterSigningOutTheSocialCallsSayOutAndTheSameAccountFindsItsProfileAgain() async throws {
        let (device, created) = try await deviceWithProfile()

        try await device.auth.signOut()
        #expect(await socialError { try await device.service.friends() } == .signedOut)

        try await device.signIn(as: "lea@example.org")
        #expect(try await device.service.me() == created)
        #expect(try await device.service.friends().count == 3)
    }

    @Test func anotherAccountStartsAgainFromTheScenario() async throws {
        let (device, first) = try await deviceWithProfile()
        let friend = try #require(try await device.service.friends().first).profile
        try await device.service.removeFriend(friend.id)

        try await device.signIn(as: "tom@example.org")
        #expect(try await device.service.me() == nil)
        let second = try await device.service.saveProfile(pseudo: try pseudo("tom.new"), displayName: "Tom")

        #expect(second.profile.id != first.profile.id)
        #expect(second.friendCode != first.friendCode)
        #expect(try await device.service.friends().count == 3)
        #expect(try await device.service.requests().received.count == 1)
    }

    @Test func goingIsKeptWhenAnotherAccountSignsIn() async throws {
        let (device, _) = try await deviceWithProfile()
        try await device.service.setGoing(true, festival: "hellfest")

        try await device.signIn(as: "tom@example.org")

        #expect(try await device.service.going().map(\.festivalId) == ["hellfest"])
    }
}
