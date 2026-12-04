import EFDomain
import SwiftUI

extension View {
    /// The confirmation of a block, a removal or a link reset (UX E18, E19, E20): nothing changes before the answer.
    func confirmsSocialPrompt(
        _ prompt: SocialPrompt?, confirm: @escaping @MainActor () async -> Void, cancel: @escaping @MainActor () -> Void
    ) -> some View {
        confirmationDialog(
            prompt?.title ?? "",
            isPresented: Binding(get: { prompt != nil }, set: { _ in }),
            titleVisibility: .visible, presenting: prompt
        ) { prompt in
            Button(
                prompt.kind == .block ? "Bloquer" : prompt.kind == .resetLink ? "Réinitialiser" : "Retirer",
                role: .destructive) { Task { await confirm() } }
            Button("Annuler", role: .cancel) { cancel() }
        } message: { prompt in
            Text(prompt.message)
        }
    }
}
