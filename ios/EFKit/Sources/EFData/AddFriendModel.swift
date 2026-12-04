import EFDomain
import Foundation
import Observation

/// E19 « Ajouter un ami »: « Pseudo » (FR-041), « Numéro » (FR-042) and « Retrouver mes contacts » (STORY-073).
/// The address book is read only after `findContacts()`, which the explicit button calls; never on launch.
@MainActor @Observable
public final class AddFriendModel {
    public enum RowState: Equatable {
        case add, requestSent, friend, requestedYou

        public var label: String {
            switch self {
            case .add: "Demander"
            case .requestSent: "Demande envoyée"
            case .friend: "Amis"
            case .requestedYou: "T'a demandé"
            }
        }
    }

    public struct Row: Equatable {
        public let person: Person
        public let state: RowState
    }

    public enum PseudoSearch: Equatable { case idle, results([Row]), empty(query: String), offline, failed }
    public enum NumberRequest: Equatable { case idle, invalid, sent, offline, failed }
    public enum ContactsMatch: Equatable { case notAsked, denied, results([Row]), noMatch, offline, failed }

    /// FR-042: whoever the number belongs to, the answer is this one.
    public static let numberSentText = "Si ce numéro a un compte, ta demande est partie."
    public static let contactsDeniedExplanation =
        "Pour retrouver tes amis, autorise l'accès aux contacts dans Réglages. Tu peux aussi taper un numéro."

    private let service: any SocialService
    private let source: any ContactsSource
    private let isDemo: Bool
    public private(set) var pseudoSearch = PseudoSearch.idle
    public private(set) var numberRequest = NumberRequest.idle
    public private(set) var contacts = ContactsMatch.notAsked
    /// iOS 18 « limited »: only the contacts the user shared are compared.
    public private(set) var contactsAreLimited = false
    /// The offline text, or the failure of an action.
    public private(set) var message: String?

    public init(service: any SocialService, contacts: any ContactsSource, isDemo: Bool) {
        self.service = service
        source = contacts
        self.isDemo = isDemo
    }

    public var demoCaption: String? { isDemo ? SocialMessage.demoCaption : nil }

    // MARK: Pseudo

    /// Starts at 3 characters; a leading « @ », capitals and spaces around are ignored.
    public func search(pseudo text: String) async {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().drop { $0 == "@" }
        guard query.count >= 3 else {
            pseudoSearch = .idle
            return
        }
        do {
            let rows = try await service.search(pseudoPrefix: String(query)).compactMap(Self.row)
            pseudoSearch = rows.isEmpty ? .empty(query: String(query)) : .results(rows)
            message = nil
        } catch is CancellationError {
            // A newer search replaced this one.
        } catch {
            pseudoSearch = isOffline(error) ? .offline : .failed
            message = SocialMessage.text(for: error)
        }
    }

    public func add(_ person: Person) async {
        guard await request(.pseudo(person.profile.pseudo)) else { return }
        if case .results(let rows) = pseudoSearch { pseudoSearch = .results(Self.sent(person, in: rows)) }
    }

    // MARK: Number

    /// « Demander en ami »: the same answer whoever the number belongs to, or nobody.
    public func requestFriend(number text: String) async {
        guard let number = PhoneNumber(text) else {
            numberRequest = .invalid
            return
        }
        do {
            try await service.requestFriend(.phone(number))
            numberRequest = .sent
            message = nil
        } catch {
            numberRequest = isOffline(error) ? .offline : .failed
            message = SocialMessage.text(for: error)
        }
    }

    // MARK: « Retrouver mes contacts »

    /// Reads the access only, never prompts. Denied: explains; back from Réglages with the access: ready again.
    public func refreshContactsAccess() {
        let access = source.access()
        contactsAreLimited = access == .limited
        if access == .denied || access == .restricted {
            contacts = .denied
        } else if contacts == .denied {
            contacts = .notAsked
        }
    }

    /// The button: asks the permission once, then sends the distinct E.164 numbers in one call.
    public func findContacts() async {
        var access = source.access()
        if access == .notDetermined { access = await source.requestAccess() }
        contactsAreLimited = access == .limited
        guard access != .denied, access != .restricted, access != .notDetermined else {
            contacts = .denied
            return
        }
        let written: [String]
        do { written = try await source.phoneNumbers() } catch {
            contacts = .failed
            return
        }
        var seen = Set<PhoneNumber>()
        let numbers = written.compactMap { PhoneNumber($0) }.filter { seen.insert($0).inserted }
        guard !numbers.isEmpty else {
            contacts = .noMatch
            return
        }
        do {
            let rows = try await service.matchNumbers(numbers).compactMap(Self.row)
            contacts = rows.isEmpty ? .noMatch : .results(rows)
            message = nil
        } catch {
            contacts = isOffline(error) ? .offline : .failed
            message = SocialMessage.text(for: error)
        }
    }

    public func addContact(_ person: Person) async {
        guard await request(.contact(person.profile.id)) else { return }
        if case .results(let rows) = contacts { contacts = .results(Self.sent(person, in: rows)) }
    }

    // MARK: Private

    private func request(_ target: FriendTarget) async -> Bool {
        do {
            try await service.requestFriend(target)
            message = nil
            return true
        } catch {
            message = SocialMessage.text(for: error)
            return false
        }
    }

    private func isOffline(_ error: Error) -> Bool { (error as? SocialError) == .offline }

    private static func row(_ person: Person) -> Row? {
        let state: RowState
        switch person.relation {
        case .none: state = .add
        case .requestSent: state = .requestSent
        case .requestReceived: state = .requestedYou
        case .friend: state = .friend
        case .me: return nil
        }
        return Row(person: person, state: state)
    }

    private static func sent(_ person: Person, in rows: [Row]) -> [Row] {
        rows.map { $0.person.profile.id == person.profile.id ? Row(person: $0.person, state: .requestSent) : $0 }
    }
}
