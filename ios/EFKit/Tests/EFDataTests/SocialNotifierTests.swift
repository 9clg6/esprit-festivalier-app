import Foundation
import Testing
import EFDomain
import EFData

// STORY-077: "une seule fois chacun" holds across relaunches ("aucun doublon quand le même événement est revu,
// y compris après relance"). The notifier asks the service for its events, keeps the ids it has already
// notified in a file of `directory` (the folder the account deletion erases), and returns the notifications to
// post. Helper `temporaryDirectory` in FavoritesStoreTests.swift; `profile`, `invitation` in EFDomainTests are
// not visible here, so the events are built inline.
//
// API the implementer provides (EFData, new file SocialNotifier.swift):
//   actor SocialNotifier {
//       init(directory: URL, events: @escaping @Sendable () async throws -> [SocialEvent])
//       func pending(festivalNames: [Festival.ID: String], preferences: NotificationPreferences) async
//           -> [SocialNotification]
//   }
// A failing `events` gives [] (offline: nothing is lost, the service returns the event next time).

private let karim = SocialProfile(id: "karim", pseudo: Pseudo("karim.b")!, displayName: "Karim")
private let accepted = SocialEvent.friendRequestAccepted(karim)
private let answer = SocialEvent.invitationAccepted(by: karim, festivalId: "hellfest")

private struct Offline: Error {}

/// A service that hands out the same events every time, like one that forgot what it announced.
private func always(_ events: [SocialEvent]) -> @Sendable () async throws -> [SocialEvent] { { events } }

@Suite struct SocialNotifierTests {
    @Test func eachEventBecomesOneNotification() async throws {
        let notifier = SocialNotifier(directory: temporaryDirectory(), events: always([accepted, answer]))

        let pending = await notifier.pending(festivalNames: ["hellfest": "Hellfest"], preferences: .init())

        #expect(pending.count == 2)
        #expect(pending.contains { $0.body == "Karim y va aussi" })
    }

    @Test func theSameEventSeenAgainIsNotNotifiedAgain() async throws {
        let notifier = SocialNotifier(directory: temporaryDirectory(), events: always([accepted]))

        let first = await notifier.pending(festivalNames: [:], preferences: .init())
        let second = await notifier.pending(festivalNames: [:], preferences: .init())

        #expect(first.count == 1)
        #expect(second.isEmpty)
    }

    @Test func theSameEventSeenAgainAfterARelaunchIsNotNotifiedAgain() async throws {
        let directory = temporaryDirectory()
        let first = await SocialNotifier(directory: directory, events: always([accepted]))
            .pending(festivalNames: [:], preferences: .init())

        let relaunched = SocialNotifier(directory: directory, events: always([accepted, answer]))
        let second = await relaunched.pending(festivalNames: ["hellfest": "Hellfest"], preferences: .init())

        #expect(first.count == 1)
        #expect(second.map(\.kind) == [.invitations], "only the new event")
    }

    @Test func aSwitchedOffTypeIsNotNotifiedAndNotReplayedWhenSwitchedOn() async throws {
        let directory = temporaryDirectory()
        var off = NotificationPreferences()
        off.friends = false
        let notifier = SocialNotifier(directory: directory, events: always([accepted]))

        let whileOff = await notifier.pending(festivalNames: [:], preferences: off)
        let afterwards = await notifier.pending(festivalNames: [:], preferences: .init())

        #expect(whileOff.isEmpty)
        #expect(afterwards.isEmpty)
    }

    @Test func aFailingServiceNotifiesNothingAndTheNextTryStillWorks() async throws {
        let directory = temporaryDirectory()
        let failing = SocialNotifier(directory: directory, events: { throw Offline() })
        let working = SocialNotifier(directory: directory, events: always([accepted]))

        let offline = await failing.pending(festivalNames: [:], preferences: .init())
        let online = await working.pending(festivalNames: [:], preferences: .init())

        #expect(offline.isEmpty)
        #expect(online.count == 1)
    }

    @Test func aDeletedFolderForgetsWhatWasNotified() async throws {
        // The account deletion erases the folder: a new account may be told the same news again.
        let directory = temporaryDirectory()
        _ = await SocialNotifier(directory: directory, events: always([accepted]))
            .pending(festivalNames: [:], preferences: .init())

        try FileManager.default.removeItem(at: directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let again = await SocialNotifier(directory: directory, events: always([accepted]))
            .pending(festivalNames: [:], preferences: .init())

        #expect(again.count == 1)
    }
}
