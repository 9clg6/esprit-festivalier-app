import Contacts
import ContactsUI
import EFData
import SwiftUI

/// The address book for « Retrouver mes contacts » (STORY-073): numbers only, no names, nothing kept.
/// Only the explicit button reaches `requestAccess()` and `phoneNumbers()`.
struct SystemContacts: ContactsSource {
    func access() -> ContactsAccess {
        let status = CNContactStore.authorizationStatus(for: .contacts)
        switch status {
        case .notDetermined: return .notDetermined
        case .restricted: return .restricted
        case .authorized: return .authorized
        // iOS 18 « limited » (raw value 4): the SDK of iOS 17 has no case for it.
        default: return status.rawValue == 4 ? .limited : .denied
        }
    }

    func requestAccess() async -> ContactsAccess {
        _ = try? await CNContactStore().requestAccess(for: .contacts)
        return access()
    }

    func phoneNumbers() async throws -> [String] {
        try await Task.detached {
            let request = CNContactFetchRequest(keysToFetch: [CNContactPhoneNumbersKey as CNKeyDescriptor])
            var numbers: [String] = []
            try CNContactStore().enumerateContacts(with: request) { contact, _ in
                numbers += contact.phoneNumbers.map(\.value.stringValue)
            }
            return numbers
        }.value
    }
}

/// The iOS contact picker: it hands over the one number tapped, with no permission (FR-042).
struct ContactNumberPicker: UIViewControllerRepresentable {
    let onPick: @MainActor @Sendable (String) -> Void

    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let picker = CNContactPickerViewController()
        picker.displayedPropertyKeys = [CNContactPhoneNumbersKey]
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: CNContactPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    final class Coordinator: NSObject, CNContactPickerDelegate, Sendable {
        let onPick: @MainActor @Sendable (String) -> Void

        init(onPick: @escaping @MainActor @Sendable (String) -> Void) { self.onPick = onPick }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty) {
            guard let number = (contactProperty.value as? CNPhoneNumber)?.stringValue else { return }
            Task { @MainActor [onPick] in onPick(number) }
        }
    }
}

#if DEBUG
/// Debug builds only: `-fakeContacts granted|denied` stands for the address book in the simulator (screenshots).
struct FakeContacts: ContactsSource {
    let grants: Bool

    func access() -> ContactsAccess { .notDetermined }
    func requestAccess() async -> ContactsAccess { grants ? .authorized : .denied }
    // Léa (a friend), Camille, Hugo, Jade, Paul (findable), Inès (not findable by number), someone unknown.
    func phoneNumbers() async throws -> [String] {
        ["06 39 98 10 00", "06 39 98 10 02", "06 39 98 10 05", "06 39 98 10 06", "06 39 98 10 09",
         "06 39 98 10 10", "06 12 34 56 78"]
    }
}
#endif
