import Foundation
import Testing
import EFDomain

// STORY-077 / FR-045 / UX P8 and P9: the four SocialEvent cases become local notifications.
// Texts from the UX doc: P9 step 2 "Léa t'invite : Hellfest" (docs/ux-design-…:143, 658) and step 3
// "Karim y va aussi" (:144). The UX doc gives no text for a friend request or its acceptance (open question):
// decided by the main session on 2026-12-09: « Léa t'a demandé en ami », « Karim a accepté ta demande »;
// unknown festival name: « Léa t'invite à un festival » (the answer keeps « Karim y va aussi »); no title.
// Taps: "La notification ouvre … la fiche du festival pour une invitation, Amis pour une demande" (PRD FR-045).
//
// API the implementer provides (EFDomain, new file SocialNotifications.swift):
//   enum SocialNotificationRoute: Sendable, Equatable { case festival(Festival.ID), friends
//       init?(userInfo: [AnyHashable: Any]) }       // nil for a userInfo that is not a social one
//   struct SocialNotification: Sendable, Equatable {
//       enum Kind: Sendable { case invitations, friends }
//       static let identifierPrefix = "social-"
//       let id: String            // starts with identifierPrefix; depends on the event only
//       let kind: Kind            // invitationReceived, invitationAccepted -> .invitations; both friend cases -> .friends
//       let title: String         // always empty: iOS shows the app name
//       let body: String
//       let route: SocialNotificationRoute
//       let userInfo: [String: String]               // SocialNotificationRoute(userInfo:) gives `route` back
//       init(_ event: SocialEvent, festivalNames: [Festival.ID: String]) }

private let lea = profile("lea")
private let karim = SocialProfile(id: "karim", pseudo: Pseudo("karim.b")!, displayName: "Karim")
private let names = ["hellfest": "Hellfest", "rock-en-seine": "Rock en Seine"]

private func request(_ id: String, from: SocialProfile) -> FriendRequest {
    FriendRequest(id: id, from: from, via: .pseudo, sentAt: socialNow)
}

@Suite struct SocialNotificationContentTests {
    @Test func aReceivedInvitationNamesTheInviterAndTheFestival() {
        let note = SocialNotification(
            .invitationReceived(invitation("i1", from: "lea", to: "me")), festivalNames: names)

        #expect(note.body == "Lea t'invite : Hellfest")
        #expect(note.kind == .invitations)
    }

    @Test func aReceivedInvitationOpensTheFestivalSheet() {
        let note = SocialNotification(
            .invitationReceived(invitation("i1", from: "lea", to: "me", festival: "rock-en-seine")),
            festivalNames: names)

        #expect(note.route == .festival("rock-en-seine"))
    }

    @Test func aFriendWhoAcceptsMyInvitationSaysHeGoesToo() {
        let note = SocialNotification(.invitationAccepted(by: karim, festivalId: "hellfest"), festivalNames: names)

        #expect(note.body == "Karim y va aussi")
        #expect(note.kind == .invitations)
        #expect(note.route == .festival("hellfest"))
    }

    @Test func aReceivedFriendRequestNamesThePersonAndOpensAmis() {
        let note = SocialNotification(.friendRequestReceived(request("r1", from: lea)), festivalNames: names)

        #expect(note.body == "Lea t'a demandé en ami")
        #expect(note.kind == .friends)
        #expect(note.route == .friends)
    }

    @Test func anAcceptedFriendRequestNamesThePersonAndOpensAmis() {
        let note = SocialNotification(.friendRequestAccepted(karim), festivalNames: names)

        #expect(note.body == "Karim a accepté ta demande")
        #expect(note.kind == .friends)
        #expect(note.route == .friends)
    }
}

@Suite struct SocialNotificationFallbackTests {
    @Test func anInvitationToAnUnknownFestivalSaysAFestival() {
        let note = SocialNotification(
            .invitationReceived(invitation("i1", from: "lea", to: "me", festival: "inconnu")), festivalNames: names)

        #expect(note.body == "Lea t'invite à un festival")
        #expect(note.route == .festival("inconnu"))
    }

    @Test func anAnswerForAnUnknownFestivalKeepsItsText() {
        let note = SocialNotification(.invitationAccepted(by: karim, festivalId: "inconnu"), festivalNames: [:])

        #expect(note.body == "Karim y va aussi")
    }

    @Test func noNotificationHasATitle() {
        let events: [SocialEvent] = [
            .invitationReceived(invitation("i1", from: "lea", to: "me")),
            .friendRequestReceived(request("r1", from: lea)),
            .friendRequestAccepted(karim),
            .invitationAccepted(by: karim, festivalId: "hellfest")
        ]

        for event in events { #expect(SocialNotification(event, festivalNames: names).title.isEmpty) }
    }
}

@Suite struct SocialNotificationIdentityTests {
    private let events: [SocialEvent] = [
        .invitationReceived(invitation("i1", from: "lea", to: "me")),
        .friendRequestReceived(request("r1", from: lea)),
        .friendRequestAccepted(karim),
        .invitationAccepted(by: karim, festivalId: "hellfest")
    ]

    @Test func everyIdentifierStartsWithTheSocialPrefix() {
        for event in events {
            #expect(SocialNotification(event, festivalNames: names).id.hasPrefix(SocialNotification.identifierPrefix))
        }
    }

    @Test func theSameEventAlwaysGivesTheSameIdentifier() {
        for event in events {
            #expect(
                SocialNotification(event, festivalNames: names).id
                    == SocialNotification(event, festivalNames: [:]).id)
        }
    }

    @Test func fourDifferentEventsGiveFourIdentifiers() {
        let ids = Set(events.map { SocialNotification($0, festivalNames: names).id })

        #expect(ids.count == 4)
    }

    @Test func twoInvitationsFromTheSamePersonHaveDifferentIdentifiers() {
        let first = SocialNotification(
            .invitationReceived(invitation("i1", from: "lea", to: "me", festival: "hellfest")), festivalNames: names)
        let second = SocialNotification(
            .invitationReceived(invitation("i2", from: "lea", to: "me", festival: "rock-en-seine")),
            festivalNames: names)

        #expect(first.id != second.id)
    }
}

@Suite struct SocialNotificationRouteTests {
    @Test func theUserInfoOfEachNotificationGivesItsRouteBack() {
        let notes = [
            SocialNotification(.invitationReceived(invitation("i1", from: "lea", to: "me")), festivalNames: names),
            SocialNotification(.invitationAccepted(by: karim, festivalId: "rock-en-seine"), festivalNames: names),
            SocialNotification(.friendRequestReceived(request("r1", from: lea)), festivalNames: names),
            SocialNotification(.friendRequestAccepted(karim), festivalNames: names)
        ]

        for note in notes {
            #expect(SocialNotificationRoute(userInfo: note.userInfo) == note.route)
        }
    }

    @Test func aUserInfoThatIsNotSocialGivesNoRoute() {
        // The reminders of festivals carry a festivalId too: they keep their own handling.
        #expect(SocialNotificationRoute(userInfo: ["festivalId": "hellfest"]) == nil)
        #expect(SocialNotificationRoute(userInfo: [:]) == nil)
    }
}
