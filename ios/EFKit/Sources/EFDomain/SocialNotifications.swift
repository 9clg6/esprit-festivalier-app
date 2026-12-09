import Foundation

/// What a tapped social notification opens (STORY-077): the festival sheet, or Amis.
public enum SocialNotificationRoute: Sendable, Equatable {
    case festival(Festival.ID)
    case friends

    /// nil when `userInfo` is not a social one (the festival reminders carry a `festivalId` too).
    public init?(userInfo: [AnyHashable: Any]) {
        switch userInfo["social"] as? String {
        case "friends": self = .friends
        case "festival": guard let id = userInfo["festivalId"] as? String else { return nil }; self = .festival(id)
        default: return nil
        }
    }
}

/// One of the four `SocialEvent` cases as a local notification (FR-045). No title: iOS shows the app name.
public struct SocialNotification: Sendable, Equatable {
    public enum Kind: Sendable { case invitations, friends }

    public static let identifierPrefix = "social-"

    /// Depends on the event only: the same news never gets two identifiers.
    public let id: String
    public let kind: Kind
    public let title = ""
    public let body: String
    public let route: SocialNotificationRoute

    public var userInfo: [String: String] {
        switch route {
        case .friends: ["social": "friends"]
        case .festival(let id): ["social": "festival", "festivalId": id]
        }
    }

    public init(_ event: SocialEvent, festivalNames: [Festival.ID: String]) {
        let prefix = Self.identifierPrefix
        switch event {
        case .invitationReceived(let invitation):
            id = "\(prefix)invitation-\(invitation.id)"
            kind = .invitations
            let festival = festivalNames[invitation.festivalId].map { " : \($0)" } ?? " à un festival"
            body = "\(invitation.from.displayName) t'invite\(festival)"
            route = .festival(invitation.festivalId)
        case .invitationAccepted(let person, let festivalId):
            id = "\(prefix)answer-\(person.id)-\(festivalId)"
            kind = .invitations
            body = "\(person.displayName) y va aussi"
            route = .festival(festivalId)
        case .friendRequestReceived(let request):
            id = "\(prefix)request-\(request.id)"
            kind = .friends
            body = "\(request.from.displayName) t'a demandé en ami"
            route = .friends
        case .friendRequestAccepted(let person):
            id = "\(prefix)accepted-\(person.id)"
            kind = .friends
            body = "\(person.displayName) a accepté ta demande"
            route = .friends
        }
    }
}

public struct SocialNotificationCheck: Sendable, Equatable {
    public let notifications: [SocialNotification]
    /// To keep for the next check.
    public let notified: Set<String>
}

/// Each news once (STORY-077). A switched-off type is recorded, not notified: switching on does not replay it.
public enum SocialNotifications {
    public static func check(
        events: [SocialEvent], festivalNames: [Festival.ID: String], notified: Set<String>,
        preferences: NotificationPreferences
    ) -> SocialNotificationCheck {
        var seen = notified
        var notifications: [SocialNotification] = []
        for event in events {
            let note = SocialNotification(event, festivalNames: festivalNames)
            guard seen.insert(note.id).inserted else { continue }
            let on = note.kind == .invitations ? preferences.invitations : preferences.friends
            if on { notifications.append(note) }
        }
        return SocialNotificationCheck(notifications: notifications, notified: seen)
    }
}
