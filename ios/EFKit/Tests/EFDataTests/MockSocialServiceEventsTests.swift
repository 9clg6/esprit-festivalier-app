import Foundation
import Testing
import EFDomain
import EFData

// STORY-070, `events()`. PRD FR-045 (four cases: invitation received, friend request received, request
// accepted, invited friend says "J'y vais !"; never for a refusal, a friend removal or a block),
// ADR-008 §4 ("rendues une seule fois") and §5 (the scenario's events are rendered by `events`).

@Suite struct MockSocialServiceEventsTests {
    // MARK: What is announced

    @Test func theScenarioAnnouncesTheReceivedInvitationAndTheReceivedRequest() async throws {
        let (device, _) = try await deviceWithProfile()
        let invitation = try #require(try await device.service.invitations().received.first)
        let request = try #require(try await device.service.requests().received.first)

        let events = try await device.service.events()

        #expect(receivedInvitationEvents(events) == [invitation])
        #expect(receivedRequestEvents(events) == [request])
        #expect(events.count == 2)
    }

    @Test func aSimulatedPersonWhoAcceptsMyRequestIsAnnounced() async throws {
        let (device, _) = try await deviceWithProfile()
        _ = try await device.service.events()
        let other = try await stranger(of: device, accepting: true)
        try await device.service.requestFriend(.code(other.friendCode))

        letTheFriendsAnswer(device)

        #expect(acceptedRequesters(try await device.service.events()) == [other.id])
    }

    @Test func aFriendWhoAcceptsMyInvitationIsAnnouncedWithTheFestival() async throws {
        let device = try await deviceGoingToMyFestival()
        _ = try await device.service.events()
        let friend = try await friend(accepting: true, on: device)
        try await device.service.invite([friend.id], to: myFestival)

        letTheFriendsAnswer(device)

        #expect(try await device.service.events() == [.invitationAccepted(by: friend, festivalId: myFestival)])
    }

    @Test func nothingIsAnnouncedBeforeTheAnswerIsDue() async throws {
        let device = try await deviceGoingToMyFestival()
        _ = try await device.service.events()
        let friend = try await friend(accepting: true, on: device)
        try await device.service.invite([friend.id], to: myFestival)

        device.clock.advance(by: demoAnswerDelay - 1)

        #expect(try await device.service.events().isEmpty)
    }

    // MARK: Once only

    @Test func anEventIsReturnedOnlyOnce() async throws {
        let (device, _) = try await deviceWithProfile()

        let first = try await device.service.events()
        let second = try await device.service.events()

        #expect(!first.isEmpty)
        #expect(second.isEmpty)
    }

    @Test func anAnswerIsAnnouncedOnlyOnceEvenWhenTheClockMovesOn() async throws {
        let device = try await deviceGoingToMyFestival()
        _ = try await device.service.events()
        let friend = try await friend(accepting: true, on: device)
        try await device.service.invite([friend.id], to: myFestival)
        letTheFriendsAnswer(device)
        #expect(invitationAnswerers(try await device.service.events()) == [friend.id])

        device.clock.advance(by: demoAnswerDelay * 100)

        #expect(try await device.service.events().isEmpty)
    }

    @Test func anEventAlreadyReturnedIsNotReturnedAgainAfterARelaunch() async throws {
        let (device, _) = try await deviceWithProfile()
        try #require(try await device.service.events().count == 2)

        let relaunched = device.relaunched()

        #expect(try await relaunched.service.events().isEmpty)
    }

    @Test func anEventNotYetReturnedIsStillThereAfterARelaunch() async throws {
        let (device, _) = try await deviceWithProfile()

        let relaunched = device.relaunched()

        #expect(try await relaunched.service.events().count == 2)
    }

    // MARK: Never a refusal, a removal or a block

    @Test func aFriendWhoDoesNotAcceptMyInvitationIsNeverAnnounced() async throws {
        let device = try await deviceGoingToMyFestival()
        _ = try await device.service.events()
        let friend = try await friend(accepting: false, on: device)
        try await device.service.invite([friend.id], to: myFestival)

        device.clock.advance(by: demoAnswerDelay * 100)

        #expect(try await device.service.events().isEmpty)
    }

    @Test func aPersonWhoDoesNotAcceptMyRequestIsNeverAnnounced() async throws {
        let (device, _) = try await deviceWithProfile()
        _ = try await device.service.events()
        let other = try await stranger(of: device, accepting: false)
        try await device.service.requestFriend(.code(other.friendCode))

        device.clock.advance(by: demoAnswerDelay * 100)

        #expect(try await device.service.events().isEmpty)
    }

    @Test func removingAFriendIsNeverAnnounced() async throws {
        let (device, _) = try await deviceWithProfile()
        _ = try await device.service.events()
        let friend = try #require(try await device.service.friends().first).profile

        try await device.service.removeFriend(friend.id)
        letTheFriendsAnswer(device)

        #expect(try await device.service.events().isEmpty)
    }

    @Test func blockingIsNeverAnnounced() async throws {
        let (device, _) = try await deviceWithProfile()
        _ = try await device.service.events()
        let friend = try #require(try await device.service.friends().first).profile

        try await device.service.setBlocked(true, friend.id)
        letTheFriendsAnswer(device)

        #expect(try await device.service.events().isEmpty)
    }

    @Test func aRefusedInvitationIAnsweredIsNeverAnnounced() async throws {
        let (device, _) = try await deviceWithProfile()
        _ = try await device.service.events()
        let invitation = try #require(try await pendingReceived(on: device).first)

        try await device.service.answer(invitation: invitation.id, going: false)

        #expect(try await device.service.events().isEmpty)
    }

    // MARK: Without an account

    @Test func eventsWithoutASessionSaysSignedOut() async {
        let device = signedOutDevice()

        #expect(await socialError { try await device.service.events() } == .signedOut)
    }

    @Test func eventsWithoutAProfileSaysNoProfile() async throws {
        let device = try await signedInDevice()

        #expect(await socialError { try await device.service.events() } == .noProfile)
    }
}
