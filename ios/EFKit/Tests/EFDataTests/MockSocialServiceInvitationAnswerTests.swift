import Foundation
import Testing
import EFDomain
import EFData

// STORY-070, receiving and answering invitations; ending them. PRD FR-044 ("J'y vais !" = FR-037 for
// the festival; "Pas cette fois" is silent; an invitation goes when the inviter no longer goes or
// the two are no longer friends), ADR-008 §3 rules 7, 9 and 10 and §5 (1 received invitation, from a
// friend, to a festival I do not go to, at the creation of the profile).

@Suite struct MockSocialServiceInvitationAnswerTests {
    // MARK: Scenario

    @Test func creatingAProfileGivesOneReceivedInvitationFromAFriend() async throws {
        let (device, me) = try await deviceWithProfile()
        let friendIDs = Set(try await device.service.friends().map(\.profile.id))

        let invitations = try await device.service.invitations()

        #expect(invitations.received.count == 1)
        #expect(invitations.sent.isEmpty)
        let invitation = try #require(invitations.received.first)
        #expect(invitation.status == .pending)
        #expect(invitation.to == me.profile)
        #expect(friendIDs.contains(invitation.from.id))
    }

    @Test func theScenarioInvitationIsToAFestivalIDoNotGoToButTheInviterGoesTo() async throws {
        let (device, _) = try await deviceWithProfile()
        let invitation = try #require(try await device.service.invitations().received.first)
        let inviter = try #require(try demoPeople().first { $0.id == invitation.from.id })

        #expect(inviter.festivals.contains(invitation.festivalId))
        #expect(try await device.service.going().filter { !$0.deleted }.isEmpty)
    }

    @Test func theScenarioInvitationIsTheSameAfterARelaunch() async throws {
        let (device, _) = try await deviceWithProfile()
        let before = try await device.service.invitations().received
        try #require(before.count == 1)

        let after = try await device.relaunched().service.invitations().received

        #expect(after == before)
    }

    // MARK: Answer "J'y vais !"

    @Test func acceptingAnInvitationSetsMeGoingToThatFestival() async throws {
        let (device, _) = try await deviceWithProfile()
        let invitation = try #require(try await pendingReceived(on: device).first)

        try await device.service.answer(invitation: invitation.id, going: true)

        let going = try await device.service.going()
        #expect(going.contains { $0.festivalId == invitation.festivalId && !$0.deleted })
    }

    @Test func acceptingAnInvitationMarksItAccepted() async throws {
        let (device, _) = try await deviceWithProfile()
        let invitation = try #require(try await pendingReceived(on: device).first)

        try await device.service.answer(invitation: invitation.id, going: true)

        let received = try await device.service.invitations().received
        #expect(received.first { $0.id == invitation.id }?.status == .accepted)
        #expect(try await pendingReceived(on: device).isEmpty)
    }

    @Test func sayingGoingFromTheFestivalPageAlsoAcceptsThePendingInvitation() async throws {
        let (device, _) = try await deviceWithProfile()
        let invitation = try #require(try await pendingReceived(on: device).first)

        try await device.service.setGoing(true, festival: invitation.festivalId)

        let received = try await device.service.invitations().received
        #expect(received.first { $0.id == invitation.id }?.status == .accepted)
    }

    @Test func answeringAnUnknownInvitationIsRefused() async throws {
        let (device, _) = try await deviceWithProfile()

        #expect(await socialError { try await device.service.answer(invitation: "nope", going: true) } == .unknownCode)
    }

    // MARK: Answer "Pas cette fois"

    @Test func decliningAnInvitationLeavesMeNotGoingAndNotPending() async throws {
        let (device, _) = try await deviceWithProfile()
        let invitation = try #require(try await pendingReceived(on: device).first)

        try await device.service.answer(invitation: invitation.id, going: false)

        #expect(try await pendingReceived(on: device).isEmpty)
        #expect(try await device.service.going().filter { !$0.deleted }.isEmpty)
    }

    @Test func decliningAnInvitationIsNotAnnouncedToAnyone() async throws {
        let (device, _) = try await deviceWithProfile()
        _ = try await device.service.events()
        let invitation = try #require(try await pendingReceived(on: device).first)

        try await device.service.answer(invitation: invitation.id, going: false)
        letTheFriendsAnswer(device)

        #expect(try await device.service.events().isEmpty)
    }

    // MARK: Rule 9, the invitations I sent end

    @Test func noLongerGoingCancelsMyPendingInvitationsForThatFestival() async throws {
        let device = try await deviceGoingToMyFestival()
        let friend = try await friend(accepting: false, on: device)
        try await device.service.invite([friend.id], to: myFestival)

        try await device.service.setGoing(false, festival: myFestival)

        #expect(try await pendingSent(on: device, festival: myFestival).isEmpty)
    }

    @Test func noLongerGoingKeepsMyInvitationsForOtherFestivals() async throws {
        let device = try await deviceGoingToMyFestival()
        try await device.service.setGoing(true, festival: "hellfest")
        let friend = try await friend(accepting: false, on: device)
        try await device.service.invite([friend.id], to: myFestival)
        try await device.service.invite([friend.id], to: "hellfest")

        try await device.service.setGoing(false, festival: "hellfest")

        #expect(try await pendingSent(on: device).map(\.festivalId) == [myFestival])
    }

    @Test func aCancelledInvitationIsNeverAnswered() async throws {
        let device = try await deviceGoingToMyFestival()
        let friend = try await friend(accepting: true, on: device)
        try await device.service.invite([friend.id], to: myFestival)
        _ = try await device.service.events()
        try await device.service.setGoing(false, festival: myFestival)

        letTheFriendsAnswer(device)

        #expect(try await sentInvitations(on: device, to: friend.id).allSatisfy { $0.status != .accepted })
        #expect(invitationAnswerers(try await device.service.events()).isEmpty)
    }

    // MARK: Rules 9 and 10, the friendship ends

    @Test func removingAFriendCancelsMyPendingInvitationsToThem() async throws {
        let device = try await deviceGoingToMyFestival()
        let friend = try await friend(accepting: false, on: device)
        try await device.service.invite([friend.id], to: myFestival)

        try await device.service.removeFriend(friend.id)

        #expect(try await pendingSent(on: device).isEmpty)
    }

    @Test func removingAFriendCancelsTheInvitationIReceivedFromThem() async throws {
        let (device, _) = try await deviceWithProfile()
        let invitation = try #require(try await pendingReceived(on: device).first)

        try await device.service.removeFriend(invitation.from.id)

        #expect(try await pendingReceived(on: device).isEmpty)
    }

    @Test func removingAFriendKeepsMyPendingInvitationsToOtherFriends() async throws {
        let device = try await deviceGoingToMyFestival()
        let removed = try await friend(accepting: true, on: device)
        let kept = try await friend(accepting: false, on: device)
        try await device.service.invite([removed.id, kept.id], to: myFestival)

        try await device.service.removeFriend(removed.id)

        #expect(try await pendingSent(on: device).map(\.to.id) == [kept.id])
    }

    @Test func blockingAFriendCancelsMyPendingInvitationsToThem() async throws {
        let device = try await deviceGoingToMyFestival()
        let friend = try await friend(accepting: false, on: device)
        try await device.service.invite([friend.id], to: myFestival)

        try await device.service.setBlocked(true, friend.id)

        #expect(try await pendingSent(on: device).isEmpty)
    }

    @Test func blockingTheInviterCancelsTheInvitationIReceivedFromThem() async throws {
        let (device, _) = try await deviceWithProfile()
        let invitation = try #require(try await pendingReceived(on: device).first)

        try await device.service.setBlocked(true, invitation.from.id)

        #expect(try await pendingReceived(on: device).isEmpty)
    }

    // MARK: Without an account

    @Test func answeringWithoutASessionSaysSignedOut() async {
        let device = signedOutDevice()

        #expect(await socialError { try await device.service.answer(invitation: "x", going: true) } == .signedOut)
    }

    @Test func answeringWithoutAProfileSaysNoProfile() async throws {
        let device = try await signedInDevice()

        #expect(await socialError { try await device.service.answer(invitation: "x", going: true) } == .noProfile)
    }
}
