import EFDomain
import SwiftUI

extension View {
    /// The confirmation of a block or a removal (UX E18, E20): nothing changes before « Bloquer » or « Retirer ».
    func confirmsSocialPrompt(
        _ prompt: SocialPrompt?, confirm: @escaping @MainActor () async -> Void, cancel: @escaping @MainActor () -> Void
    ) -> some View {
        confirmationDialog(
            prompt?.title ?? "",
            isPresented: Binding(get: { prompt != nil }, set: { _ in }),
            titleVisibility: .visible, presenting: prompt
        ) { prompt in
            Button(prompt.kind == .block ? "Bloquer" : "Retirer", role: .destructive) { Task { await confirm() } }
            Button("Annuler", role: .cancel) { cancel() }
        } message: { prompt in
            Text(prompt.message)
        }
    }
}
