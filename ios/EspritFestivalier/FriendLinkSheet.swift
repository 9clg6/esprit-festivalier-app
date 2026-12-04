import EFData
import EFDesign
import SwiftUI

/// What an opened friend link shows (STORY-074): E20 on the person, or the reason there is none.
struct FriendLinkSheet: View {
    let environment: AppEnvironment
    @State private var showsSignIn = false
    @State private var showsProfileForm = false

    private var opener: FriendLinkOpener { environment.linkOpener }

    // A sheet of `RootView` does not see the models set on its tabs: they are given again here.
    var body: some View {
        content
            .environment(environment.social)
            .environment(environment.account)
            .environment(environment.invitations)
            .tint(EFColorToken.accentFill.color)
    }

    @ViewBuilder private var content: some View {
        if let sheet = opener.sheet {
            PersonSheetView(model: sheet, environment: environment)
        } else {
            NavigationStack {
                EmptyState(
                    systemImage: symbol, title: title, message: message, actionTitle: actionTitle, action: action)
                    .padding(.top, 48)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .background(EFColorToken.bg.color)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button { opener.dismiss() } label: { Image(systemName: "xmark") }
                                .accessibilityLabel("Fermer")
                        }
                    }
                    .navigationBarTitleDisplayMode(.inline)
            }
            .sheet(isPresented: $showsSignIn) { SignInSheet() }
            .sheet(isPresented: $showsProfileForm) {
                ProfileFormView(service: environment.socialService, existing: nil) { _ in
                    Task { await opener.resume() }
                }
            }
            .task(id: environment.account.session?.userId) {
                if opener.outcome == .signedOut, environment.account.session != nil { await opener.resume() }
            }
        }
    }

    private var symbol: String {
        switch opener.outcome {
        case .offline, .failed: "wifi.exclamationmark"
        case .signedOut: "person.2"
        case .noProfile: "person.crop.circle.badge.plus"
        default: "link.badge.plus"
        }
    }

    private var title: String {
        switch opener.outcome {
        case .signedOut: "Connecte-toi pour ouvrir ce lien"
        case .noProfile: "Choisis un pseudo pour ouvrir ce lien"
        case .offline: opener.notice ?? ""
        case .failed: opener.notice ?? ""
        default: opener.notice ?? "Ce lien n'est plus valable"
        }
    }

    private var message: String {
        switch opener.outcome {
        case .signedOut: "Ton ami t'attend après la connexion."
        case .noProfile: "Tes amis te trouveront avec ce pseudo."
        case .offline, .failed: "Le lien est gardé : réessaie quand tu veux."
        default: "Demande à ton ami de t'envoyer son lien actuel."
        }
    }

    private var actionTitle: String? {
        switch opener.outcome {
        case .signedOut: "Se connecter"
        case .noProfile: "Créer mon profil"
        case .offline, .failed: "Réessayer"
        default: nil
        }
    }

    private func action() {
        switch opener.outcome {
        case .signedOut: showsSignIn = true
        case .noProfile: showsProfileForm = true
        case .offline, .failed: Task { await opener.resume() }
        default: break
        }
    }
}
