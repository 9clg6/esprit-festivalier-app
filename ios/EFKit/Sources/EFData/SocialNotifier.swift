import EFDomain
import Foundation

/// Asks the service for its news and keeps which were notified in `directory` (the folder the account deletion
/// erases), so a relaunch never notifies the same news twice (STORY-077).
public actor SocialNotifier {
    private let file: URL
    private let events: @Sendable () async throws -> [SocialEvent]

    public init(directory: URL, events: @escaping @Sendable () async throws -> [SocialEvent]) {
        file = directory.appending(path: "notified-social.json")
        self.events = events
    }

    /// Offline gives []: the service returns the news next time.
    public func pending(
        festivalNames: [Festival.ID: String], preferences: NotificationPreferences
    ) async -> [SocialNotification] {
        guard let news = try? await events() else { return [] }
        let stored = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([String].self, from: $0) }
        let result = SocialNotifications.check(
            events: news, festivalNames: festivalNames, notified: Set(stored ?? []), preferences: preferences)
        let folder = file.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(result.notified.sorted()).write(to: file, options: .atomic)
        return result.notifications
    }
}
