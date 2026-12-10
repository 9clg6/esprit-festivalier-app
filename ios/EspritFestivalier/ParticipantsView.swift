import EFData
import EFDesign
import EFDomain
import SwiftUI

/// E17 « Participants » (STORY-075): the total, my friends who go, then the others by number.
struct ParticipantsView: View {
    private struct OpenedPerson: Identifiable {
        let profile: SocialProfile
        var id: String { profile.id }
    }

    let environment: AppEnvironment
    @Environment(AccountModel.self) private var account
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: ParticipantsModel
    @State private var opened: OpenedPerson?
    @State private var showsSignIn = false
    @State private var showsProfileForm = false
    @State private var showsAddFriend = false
    @State private var loadedAt: Date?
    @State private var festival: Festival?
    @State private var inviting: InviteTarget?

    private let festivalID: Festival.ID

    init(festival: Festival.ID, environment: AppEnvironment) {
        self.environment = environment
        festivalID = festival
        _model = State(initialValue: ParticipantsModel(
            service: environment.socialService, festival: festival, isDemo: environment.isDemo))
    }

    var body: some View {
        content
            .background(EFColorToken.bg.color)
            .navigationTitle("Qui y va")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .top, spacing: 0) {
                if model.isOffline, let loadedAt { OfflineBanner(cachedAt: loadedAt) }
            }
            .task(id: "\(scenePhase)\(account.session?.userId ?? "")") { await refresh() }
            .task { festival = try? await environment.festivals.festival(id: festivalID).festival }
            .inviteSheet($inviting, environment: environment)
            .sheet(item: $opened) { item in
                PersonSheetView(person: Person(profile: item.profile, relation: .friend), environment: environment)
            }
            .addFriendSheet($showsAddFriend, environment: environment) { await refresh() }
            .sheet(isPresented: $showsSignIn) { SignInSheet() }
            .sheet(isPresented: $showsProfileForm) {
                ProfileFormView(service: environment.socialService, existing: nil) { _ in
                    environment.notifications.offerPermission()
                    Task { await refresh() }
                }
            }
    }

    private func refresh() async {
        await model.load()
        if !model.isOffline { loadedAt = appNow() }
    }

    @ViewBuilder private var content: some View {
        switch model.screen {
        case .loading:
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(0..<4, id: \.self) { _ in SkeletonBlock(cornerRadius: 16).frame(height: 72) }
                }
                .padding(16)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Chargement")
        case .failed:
            ScrollView {
                EmptyState(
                    systemImage: "wifi.exclamationmark", title: "Impossible de charger la liste",
                    message: "Vérifie ta connexion, puis réessaie.", actionTitle: "Réessayer"
                ) { Task { await refresh() } }
                .padding(.top, 48)
            }
        case .list, .noFriends, .signedOut, .noProfile:
            list
        }
    }

    private var list: some View {
        List {
            Section {
                summary.listRowBackground(Color.clear)
            }
            if model.canInvite, let festival, !festival.hasEnded(at: appNow()) {
                Section {
                    SecondaryButton("Inviter des amis") { inviting = InviteTarget(festival: festival) }
                        .listRowBackground(Color.clear)
                }
            }
            if let message = model.emptyMessage { Section { emptyRow(message) } }
            if let title = model.friendsTitle {
                Section {
                    ForEach(model.friends) { friendRow($0) }
                } header: {
                    SectionHeader(title.uppercased()).textCase(nil)
                }
            }
            if let line = model.privacyLine {
                Section { Text(line).efText(.caption).foregroundStyle(EFTextColor.muted.color) }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            if model.othersText != nil || model.demoCaption != nil {
                Section {
                    if let others = model.othersText {
                        Text(others.uppercased()).efText(.sectionHeader).foregroundStyle(EFTextColor.muted.color)
                    }
                    if let caption = model.demoCaption { DemoCaption(text: caption) }
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
        }
        .scrollContentBackground(.hidden)
        .refreshable { await refresh() }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let total = model.totalText {
                Text(total).efText(.title2).foregroundStyle(EFTextColor.ink.color)
            }
            // « Tu y vas » already says it when I am the only one.
            if let going = model.goingLine, model.totalText != "Tu y vas" {
                Text(going).efText(.strongLabel).foregroundStyle(EFTextColor.accentDark.color)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func emptyRow(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(message).efText(.body).foregroundStyle(EFTextColor.ink.color)
            switch model.screen {
            case .signedOut: PrimaryButton("Se connecter") { showsSignIn = true }
            case .noProfile: PrimaryButton("Créer mon profil") { showsProfileForm = true }
            case .noFriends: SecondaryButton("Ajouter un ami") { showsAddFriend = true }
            default: EmptyView()
            }
        }
        .padding(.vertical, 4)
        .listRowBackground(EFColorToken.card.color)
    }

    private func friendRow(_ profile: SocialProfile) -> some View {
        Button { opened = OpenedPerson(profile: profile) } label: {
            HStack {
                PersonRow(name: profile.displayName, pseudo: profile.pseudo.value)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(EFTextColor.muted.color)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(EFColorToken.card.color)
    }
}
