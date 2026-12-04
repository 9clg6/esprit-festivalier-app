import Foundation
import Testing
import EFDomain
import EFData

// Shared helpers for the STORY-073 specs (E19 « Ajouter un ami », « Retrouver mes contacts », findability settings).
// Need: docs/sprint-plan STORY-073; PRD FR-041, FR-042; UX E19, E12; ADR-008 §3 (rules 10, 13); and the decision of
// 2026-12-04 « Retrouver mes contacts » (opt-in button, never on launch, Apple 5.1.2: nothing kept, nobody
// messaged, no « tout ajouter »).
//
// Assumed API, EFDomain:
//   SocialService gains one method (the mock first, STORY-068 style):
//     func matchNumbers(_ numbers: [PhoneNumber]) async throws -> [Person]   // people findable by number, file order
//     signed out -> .signedOut, offline -> .offline; stores nothing, sends no request.
//   FriendTarget gains `case contact(SocialProfile.ID)`: a request from « Retrouver mes contacts ». The mock refuses
//     (.unknownCode) anybody who is not findable by number or is hidden by a block.
//   `requestFriend(.phone)` of the mock now sends the request only to someone findable by number and not blocked;
//     for everybody else it still returns silently, like for an unknown number (ADR-008 rule 13).
// Assumed API, EFData:
//   public enum ContactsAccess: Sendable, Equatable { case notDetermined, denied, restricted, limited, authorized }
//   public protocol ContactsSource: Sendable {
//       func access() -> ContactsAccess              // never prompts
//       func requestAccess() async -> ContactsAccess // shows the iOS prompt, answers the new status
//       func phoneNumbers() async throws -> [String] // raw numbers only, as written; no names
//   }
//   @MainActor @Observable public final class AddFriendModel   (see AddFriendModel*Tests.swift)
//   @MainActor @Observable public final class FindabilityModel (see FindabilityModelTests.swift)
// Assumed data (EFData/Resources/social-demo.json): two optional keys per simulated person,
//   "findableByPseudo" and "findableByPhone" (default true when absent). The data holds at least one person who is
//   not findable by pseudo but is by number, and at least one who is not findable by number but is by pseudo.

let offlineText = "Pas de réseau. Réessaie plus tard."

/// A contacts source driven by hand; counts what the app asks of it.
final class FakeContacts: ContactsSource, @unchecked Sendable {
    struct Unreadable: Error {}

    private let lock = NSLock()
    private var status: ContactsAccess
    private let answer: ContactsAccess
    private var asked = 0
    private var reads = 0
    private var numbersToRead: [String]
    private var failing = false

    /// `answer`: the status after the user answers the prompt.
    init(status: ContactsAccess = .notDetermined, answer: ContactsAccess = .authorized, numbers: [String] = []) {
        self.status = status
        self.answer = answer
        numbersToRead = numbers
    }

    var requestCount: Int { lock.withLock { asked } }
    var readCount: Int { lock.withLock { reads } }
    func setStatus(_ new: ContactsAccess) { lock.withLock { status = new } }
    func setNumbers(_ new: [String]) { lock.withLock { numbersToRead = new } }
    func failReading() { lock.withLock { failing = true } }

    func access() -> ContactsAccess { lock.withLock { status } }

    func requestAccess() async -> ContactsAccess {
        lock.withLock {
            asked += 1
            status = answer
            return status
        }
    }

    func phoneNumbers() async throws -> [String] {
        let (fails, numbers) = lock.withLock { () -> (Bool, [String]) in
            reads += 1
            return (failing, numbersToRead)
        }
        if fails { throw Unreadable() }
        return numbers
    }
}

/// `social-demo.json` with the findability keys the tests need.
struct DemoFindability: Decodable {
    let id: String
    let pseudo: String
    let displayName: String
    let phone: String
    let findableByPseudo: Bool?
    let findableByPhone: Bool?

    var byPseudo: Bool { findableByPseudo ?? true }
    var byPhone: Bool { findableByPhone ?? true }
    var number: PhoneNumber { PhoneNumber(phone)! }
    /// How a French contact card writes it: `06 39 98 10 00`.
    var localWriting: String {
        let digits = Array("0" + phone.dropFirst(3))
        return stride(from: 0, to: digits.count, by: 2).map { String(digits[$0..<min($0 + 2, digits.count)]) }
            .joined(separator: " ")
    }
}

func demoFindability() throws -> [DemoFindability] {
    let resource = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Sources/EFData/Resources/social-demo.json")
    return try JSONDecoder().decode([DemoFindability].self, from: Data(contentsOf: resource))
}

/// The simulated people I do not know yet (neither friends nor the asker), as `strangers(of:)` finds them.
func unknownPeople(of device: Device) async throws -> [DemoFindability] {
    let ids = Set(try await strangers(of: device).map(\.id))
    return try demoFindability().filter { ids.contains($0.id) }
}

/// Every byte the mock keeps for this device, to prove what is not kept.
func everythingKept(in device: Device) -> String {
    let files = FileManager.default.enumerator(at: device.directory, includingPropertiesForKeys: nil)
    var text = ""
    while let url = files?.nextObject() as? URL {
        if let data = try? Data(contentsOf: url) { text += String(bytes: data, encoding: .utf8) ?? "" }
    }
    return text
}

@MainActor
func addFriendModel(
    _ device: Device, contacts: FakeContacts = FakeContacts(), isDemo: Bool = true
) -> ( // swiftlint:disable:this large_tuple
    model: AddFriendModel, network: OfflineSwitch, contacts: FakeContacts
) {
    let (service, network) = switchable(device)
    return (AddFriendModel(service: service, contacts: contacts, isDemo: isDemo), network, contacts)
}
