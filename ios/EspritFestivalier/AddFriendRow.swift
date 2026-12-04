import EFData
import EFDesign
import EFDomain
import SwiftUI

/// A person found for E19: one tap on her opens E20; « Demander » is its own button, so the row never hides it.
struct AddFriendRow: View {
    let row: AddFriendModel.Row
    let open: (Person) -> Void
    let add: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let profile = row.person.profile
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            Button { open(row.person) } label: {
                PersonRow(name: profile.displayName, pseudo: profile.pseudo.value)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                PersonRow.accessibilityLabel(
                    name: profile.displayName, pseudo: profile.pseudo.value, festivalCount: nil)
                    + (row.state == .add ? "" : ", \(row.state.label)"))
            if row.state == .add {
                Button("Demander", action: add)
                    .buttonStyle(.bordered)
                    .tint(EFColorToken.accentFill.color)
                    .frame(minHeight: 44)
                    .accessibilityLabel("Demander \(profile.displayName) en ami")
            } else {
                Text(row.state.label)
                    .efText(.bodySecondary)
                    .foregroundStyle(EFTextColor.ink2.color)
                    .accessibilityHidden(true)
            }
        }
        .listRowBackground(EFColorToken.card.color)
    }
}
