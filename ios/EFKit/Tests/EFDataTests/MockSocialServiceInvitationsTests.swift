import Foundation
import Testing
import EFDomain
import EFData

// STORY-070, sending invitations. PRD FR-044 (only friends; only to a festival I go to that is not
// over; not those who already go or that I already invited; one per friend and festival, for ever),
// ADR-008 §3 rules 1 and 6, one typed error per refusal (`SocialError`).

@Suite struct MockSocialServiceInvitationsTests {
    @Test func invitingAFriendShowsAPendingSentInvitation() async throws {
        let device = try await deviceGoingToMyFestival()
        let friend = try await friend(accepting: false, on: device)

        try await device.service.invite([friend.id], to: myFestival)

        let sent = try #require(try await sentInvitations(on: device).first)
        #expect(sent.to == friend)
        #expect(sent.festivalId == myFestival)
        #expect(sent.status == .pending)
        #expect(sent.from.pseudo.value == myPseudo)
    }

    @Test func invitingSeveralFriendsAtOnceSendsOneInvitationEach() async throws {
        let device = try await deviceGoingToMyFestival()
        let ids = try await device.service.friends().map(\.profile.id)

        try await device.service.invite(ids, to: myFestival)

        #expect(Set(try await sentInvitations(on: device).map(\.to.id)) == Set(ids))
    }

    @Test func aSentInvitationSurvivesARelaunch() async throws {
        let device = try await deviceGoingToMyFestival()
        let friend = try await friend(accepting: false, on: device)
        try await device.service.invite([friend.id], to: myFestival)

        let relaunched = device.relaunched()

        #expect(try await sentInvitations(on: relaunched).map(\.to.id) == [friend.id])
    }

    @Test func aPersonWhoIsNotMyFriendCannotBeInvited() async throws {
        let device = try await deviceGoingToMyFestival()
        let other = try await stranger(of: device, accepting: true)

        #expect(await socialError { try await device.service.invite([other.id], to: myFestival) } == .notFriends)
        #expect(try await sentInvitations(on: device).isEmpty)
    }

    @Test func iCannotInviteMyself() async throws {
        let (device, me) = try await deviceWithProfile()
        try await device.service.setGoing(true, festival: myFestival)

        #expect(await socialError { try await device.service.invite([me.profile.id], to: myFestival) } != nil)
        #expect(try await sentInvitations(on: device).isEmpty)
    }

    @Test func iCannotInviteToAFestivalIDoNotGoTo() async throws {
        let (device, _) = try await deviceWithProfile()
        let friend = try await friend(accepting: false, on: device)

        #expect(await socialError { try await device.service.invite([friend.id], to: myFestival) } == .notGoing)
        #expect(try await sentInvitations(on: device).isEmpty)
    }

    @Test func iCannotInviteToAFestivalIHaveLeft() async throws {
        let device = try await deviceGoingToMyFestival()
        let friend = try await friend(accepting: false, on: device)
        try await device.service.setGoing(false, festival: myFestival)

        #expect(await socialError { try await device.service.invite([friend.id], to: myFestival) } == .notGoing)
    }

    @Test func iCannotInviteToAFestivalThatIsOver() async throws {
        let device = try await deviceGoingToMyFestival()
        let friend = try await friend(accepting: false, on: device)
        device.clock.advance(by: 30 * 24 * 3600)

        #expect(await socialError { try await device.service.invite([friend.id], to: myFestival) } == .festivalEnded)
    }

    @Test func iCannotInviteAFriendWhoAlreadyGoes() async throws {
        let (device, _) = try await deviceWithProfile()
        let ids = Set(try await device.service.friends().map(\.profile.id))
        let friend = try #require(try demoPeople().first { ids.contains($0.id) && !$0.festivals.isEmpty })
        let festival = try #require(friend.festivals.first)
        try await device.service.setGoing(true, festival: festival)

        #expect(await socialError { try await device.service.invite([friend.id], to: festival) } == .alreadyGoing)
        #expect(try await sentInvitations(on: device).isEmpty)
    }

    @Test func iCannotInviteTheSameFriendTwiceToTheSameFestival() async throws {
        let device = try await deviceGoingToMyFestival()
        let friend = try await friend(accepting: false, on: device)
        try await device.service.invite([friend.id], to: myFestival)

        #expect(await socialError { try await device.service.invite([friend.id], to: myFestival) } == .alreadyInvited)
        #expect(try await sentInvitations(on: device, to: friend.id).count == 1)
    }

    @Test func iCanInviteTheSameFriendToAnotherFestival() async throws {
        let device = try await deviceGoingToMyFestival()
        let friend = try await friend(accepting: false, on: device)
        try await device.service.setGoing(true, festival: "hellfest")
        try await device.service.invite([friend.id], to: myFestival)

        try await device.service.invite([friend.id], to: "hellfest")

        #expect(Set(try await sentInvitations(on: device).map(\.festivalId)) == [myFestival, "hellfest"])
    }

    @Test func iCannotInviteSomeoneIHaveBlocked() async throws {
        let device = try await deviceGoingToMyFestival()
        let friend = try await friend(accepting: true, on: device)
        try await device.service.setBlocked(true, friend.id)

        #expect(await socialError { try await device.service.invite([friend.id], to: myFestival) } == .notFriends)
        #expect(try await sentInvitations(on: device).isEmpty)
    }

    @Test func iCannotInviteSomeoneIHaveRemovedFromMyFriends() async throws {
        let device = try await deviceGoingToMyFestival()
        let friend = try await friend(accepting: true, on: device)
        try await device.service.removeFriend(friend.id)

        #expect(await socialError { try await device.service.invite([friend.id], to: myFestival) } == .notFriends)
    }

    // MARK: Simulated answers

    @Test func aFriendWhoAcceptsInvitationsAnswersOnceTheDelayHasPassed() async throws {
        let device = try await deviceGoingToMyFestival()
        let friend = try await friend(accepting: true, on: device)
        try await device.service.invite([friend.id], to: myFestival)

        letTheFriendsAnswer(device)

        #expect(try await sentInvitations(on: device, to: friend.id).map(\.status) == [.accepted])
    }

    @Test func noInvitationIsAnsweredBeforeTheDelayHasPassed() async throws {
        let device = try await deviceGoingToMyFestival()
        let friend = try await friend(accepting: true, on: device)
        try await device.service.invite([friend.id], to: myFestival)

        device.clock.advance(by: demoAnswerDelay - 1)

        #expect(try await sentInvitations(on: device, to: friend.id).map(\.status) == [.pending])
    }

    @Test func aFriendWhoDoesNotAcceptInvitationsLeavesThemPendingForEver() async throws {
        let device = try await deviceGoingToMyFestival()
        let friend = try await friend(accepting: false, on: device)
        try await device.service.invite([friend.id], to: myFestival)

        device.clock.advance(by: demoAnswerDelay * 100)

        #expect(try await sentInvitations(on: device, to: friend.id).map(\.status) == [.pending])
    }

    @Test func theAnswerOfAFriendIsTheSameAfterARelaunch() async throws {
        let device = try await deviceGoingToMyFestival()
        let friend = try await friend(accepting: true, on: device)
        try await device.service.invite([friend.id], to: myFestival)

        let relaunched = device.relaunched()
        letTheFriendsAnswer(relaunched)

        #expect(try await sentInvitations(on: relaunched, to: friend.id).map(\.status) == [.accepted])
    }

    // MARK: Without an account

    @Test func invitingWithoutASessionSaysSignedOut() async {
        let device = signedOutDevice()

        #expect(await socialError { try await device.service.invite(["demo-user-01"], to: myFestival) } == .signedOut)
        #expect(await socialError { try await device.service.invitations() } == .signedOut)
    }

    @Test func invitingWithoutAProfileSaysNoProfile() async throws {
        let device = try await signedInDevice()

        #expect(await socialError { try await device.service.invite(["demo-user-01"], to: myFestival) } == .noProfile)
        #expect(await socialError { try await device.service.invitations() } == .noProfile)
    }
}
