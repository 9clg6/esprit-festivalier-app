import EFData
import EFDesign
import EFDomain
import SwiftUI

/// E22 « Mon profil » (STORY-072): the pseudo and the name friends see. `existing` nil creates the profile.
struct ProfileFormView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var form: ProfileFormModel
    @State private var isSaving = false
    @FocusState private var focus: Field?
    private let isEditing: Bool
    private let onSaved: (MyProfile) -> Void

    private enum Field { case pseudo, name }

    init(service: any SocialService, existing: MyProfile?, onSaved: @escaping (MyProfile) -> Void) {
        _form = State(initialValue: ProfileFormModel(service: service, existing: existing))
        isEditing = existing != nil
        self.onSaved = onSaved
    }

    var body: some View {
        @Bindable var form = form
        #if DEBUG
        // Debug builds only: `-formError YES` types a short pseudo and saves (screenshots).
        let showsError = UserDefaults.standard.bool(forKey: "formError")
        #endif
        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PersonAvatar(name: form.displayName.isEmpty ? form.pseudoText : form.displayName, size: 80)
                        .frame(maxWidth: .infinity)
                    field("Pseudo", error: form.pseudoError, hint: form.pseudoHint) {
                        HStack(spacing: 2) {
                            Text("@").foregroundStyle(EFTextColor.muted.color)
                            TextField("pseudo", text: $form.pseudoText)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.asciiCapable)
                                .focused($focus, equals: .pseudo)
                                .submitLabel(.next)
                                .onSubmit { focus = .name }
                        }
                    }
                    field("Nom affiché", error: form.displayNameError, hint: nil) {
                        TextField("Nom affiché", text: $form.displayName)
                            .focused($focus, equals: .name)
                            .submitLabel(.done)
                    }
                    Text(form.friendsSeeText)
                        .efText(.bodySecondary)
                        .foregroundStyle(EFTextColor.ink2.color)
                    if !isEditing {
                        Toggle(form.ageConfirmationLabel, isOn: $form.isOver15)
                            .efText(.body)
                            .foregroundStyle(EFTextColor.ink.color)
                            .tint(EFColorToken.accentFill.color)
                    }
                    if let error = form.submitError {
                        Text(error)
                            .efText(.bodySecondary)
                            .foregroundStyle(EFTextColor.ink.color)
                            .onAppear { AccessibilityNotification.Announcement(error).post() }
                    }
                }
                .padding(16)
            }
            // Out of the scrolled content: the safe area follows the keyboard, so the button stays above it.
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(form.submitTitle, layout: .bottom) { save() }
                    .disabled(!form.canSubmit || isSaving)
                    .padding(16)
                    .background(EFColorToken.bg.color)
            }
            #if DEBUG
            .task {
                guard showsError else { return }
                form.pseudoText = "ab"
                form.isOver15 = true
                await form.submit()
            }
            #endif
            .scrollDismissesKeyboard(.interactively)
            .background(EFColorToken.bg.color)
            .navigationTitle("Mon profil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
        }
    }

    private func save() {
        isSaving = true
        Task {
            await form.submit()
            isSaving = false
            if let saved = form.savedProfile {
                onSaved(saved)
                dismiss()
            }
        }
    }

    /// A label, the field, then its error under it (or the hint).
    private func field<Content: View>(
        _ title: String, error: String?, hint: String?, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .efText(.strongLabel)
                .foregroundStyle(EFTextColor.ink.color)
                .accessibilityAddTraits(.isHeader)
            content()
                .efText(.body)
                .foregroundStyle(EFTextColor.ink.color)
                .padding(.horizontal, 12)
                .frame(minHeight: 48)
                .background(EFColorToken.card.color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(
                            error == nil ? EFColorToken.line.color : EFColorToken.deep.color,
                            lineWidth: error == nil ? 1 : 2)
                }
            if let error {
                Label(error, systemImage: "exclamationmark.circle.fill")
                    .efText(.bodySecondary)
                    .foregroundStyle(EFTextColor.ink.color)
                    .onAppear { AccessibilityNotification.Announcement(error).post() }
            } else if let hint {
                Text(hint).efText(.bodySecondary).foregroundStyle(EFTextColor.muted.color)
            }
        }
    }
}
