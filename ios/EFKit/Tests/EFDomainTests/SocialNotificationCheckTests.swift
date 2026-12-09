import Foundation
import Testing
import EFDomain

// STORY-077: "une seule fois chacun" and the two switches « Invitations » and « Amis » (FR-045, FR-010).
// Same shape as NewArticles.check (STORY-027): the caller keeps `notified` and feeds it back next time.
//
// API the implementer provides (EFDomain, same file as SocialNotification):
//   struct SocialNotificationCheck: Sendable, Equatable { let notifications: [SocialNotification]; let notified: Set<String> }
//   enum SocialNotifications {
//       static func check(events: [SocialEvent], festivalNames: [Festival.ID: String], notified: Set<String>,
//                         preferences: NotificationPreferences) -> SocialNotificationCheck }
// `notified` holds the notification ids already seen (notified or switched off). A switched-off event is recorded,
// not notified: switching on later does not replay old news (assumption, to confirm with the product owner).
// Input order is kept.

private let karim = SocialProfile(id: "karim", pseudo: Pseudo("karim.b")!, displayName: "Karim")
private let invitationEvent = SocialEvent.invitationReceived(invitation("i1", from: "lea", to: "me"))
private let requestEvent = SocialEvent.friendRequestReceived(
    FriendRequest(id: "r1", from: profile("lea"), via: .link, sentAt: socialNow))
private let acceptedEvent = SocialEvent.friendRequestAccepted(karim)
private let answerEvent = SocialEvent.invitationAccepted(by: karim, festivalId: "hellfest")
private let names = ["hellfest": "Hellfest"]

private func check(
    _ events: [SocialEvent], notified: Set<String> = [], preferences: NotificationPreferences = .init()
) -> SocialNotificationCheck {
    SocialNotifications.check(events: events, festivalNames: names, notified: notified, preferences: preferences)
}

@Suite struct SocialNotificationCheckTests {
    @Test func theFourCasesAreAllNotified() {
        let result = check([invitationEvent, requestEvent, acceptedEvent, answerEvent])

        #expect(result.notifications.count == 4)
    }

    @Test func noEventNotifiesNothing() {
        let result = check([])

        #expect(result.notifications.isEmpty)
        #expect(result.notified.isEmpty)
    }

    @Test func theOrderOfTheEventsIsKept() {
        let result = check([requestEvent, invitationEvent])

        #expect(result.notifications.map(\.kind) == [.friends, .invitations])
    }

    @Test func anEventSeenAgainWithTheReturnedSetIsNotNotifiedAgain() {
        let first = check([invitationEvent, requestEvent])
        let second = check([invitationEvent, requestEvent], notified: first.notified)

        #expect(first.notifications.count == 2)
        #expect(second.notifications.isEmpty)
    }

    @Test func aNewEventIsNotifiedWhileTheOldOnesAreNot() {
        let first = check([invitationEvent])
        let second = check([invitationEvent, acceptedEvent], notified: first.notified)

        #expect(second.notifications.map(\.kind) == [.friends])
    }

    @Test func theSameEventTwiceInOneBatchIsNotifiedOnce() {
        let result = check([invitationEvent, invitationEvent])

        #expect(result.notifications.count == 1)
    }

    @Test func theReturnedSetKeepsWhatWasAlreadyNotified() {
        let first = check([invitationEvent])
        let second = check([requestEvent], notified: first.notified)

        #expect(second.notified.isSuperset(of: first.notified))
        #expect(second.notified.count == 2)
    }
}

@Suite struct SocialNotificationSwitchesTests {
    @Test func switchedOffInvitationsNotifyNoInvitationNorAnswer() {
        var preferences = NotificationPreferences()
        preferences.invitations = false

        let result = check([invitationEvent, answerEvent, requestEvent, acceptedEvent], preferences: preferences)

        #expect(result.notifications.map(\.kind) == [.friends, .friends])
    }

    @Test func switchedOffFriendsNotifyNoRequestNorAcceptance() {
        var preferences = NotificationPreferences()
        preferences.friends = false

        let result = check([invitationEvent, answerEvent, requestEvent, acceptedEvent], preferences: preferences)

        #expect(result.notifications.map(\.kind) == [.invitations, .invitations])
    }

    @Test func aSwitchedOffEventIsRecordedSoSwitchingOnDoesNotReplayIt() {
        var off = NotificationPreferences()
        off.invitations = false
        let first = check([invitationEvent], preferences: off)
        let second = check([invitationEvent], notified: first.notified)

        #expect(first.notifications.isEmpty)
        #expect(second.notifications.isEmpty)
    }

    @Test func bothSwitchesAreOnByDefault() {
        #expect(NotificationPreferences().invitations)
        #expect(NotificationPreferences().friends)
    }
}
