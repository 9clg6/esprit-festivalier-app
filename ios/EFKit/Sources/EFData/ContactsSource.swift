/// What the app may read of the address book (STORY-073, « Retrouver mes contacts »).
public enum ContactsAccess: Sendable, Equatable { case notDetermined, denied, restricted, limited, authorized }

/// The address book, behind a protocol: the app target implements it with `CNContactStore`.
/// Raw numbers only, no names; nothing is kept.
public protocol ContactsSource: Sendable {
    /// Never prompts.
    func access() -> ContactsAccess
    /// Shows the iOS prompt; answers the new status.
    func requestAccess() async -> ContactsAccess
    /// The numbers as written in the contacts.
    func phoneNumbers() async throws -> [String]
}
