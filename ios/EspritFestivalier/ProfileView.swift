import EFData
import EFDesign
import EFDomain
import SwiftUI
import UserNotifications

/// E12: account, notifications, privacy, about (STORY-022, STORY-032). A sheet opened by the top-right
/// « Profil » button of every tab root (STORY-084).
struct ProfileView: View {
    let environment: AppEnvironment
    @Environment(NotificationsModel.self) private var notificationsModel
    @Environment(AccountModel.self) private var account
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @AppStorage(PicksModel.leadKey) private var lead = ReminderLead.default.rawValue
    @State private var status: UNAuthorizationStatus?
    @State private var showsSignIn = false
    @State private var confirmsDeletion = false
    @State private var accountError: String?
    @State private var safariURL: SafariItem?
    @State private var measuresAudience = true

    var body: some View {
        NavigationStack {
            Form {
                accountSection
                Section("Notifications") { notifications }
                favoriteRemindersSection
                socialSection
                articlesSection
                Section {
                    Toggle("Concerts cochés", isOn: concertsBinding)
                    Picker("Prévenir", selection: $lead) {
                        ForEach(ReminderLead.allCases, id: \.rawValue) { lead in
                            Text("\(lead.rawValue) min avant").tag(lead.rawValue)
                        }
                    }
                    .disabled(!notificationsModel.preferences.concerts)
                } header: {
                    Text("Rappels de concerts")
                } footer: {
                    Text("Une notification avant chaque concert coché dans tes timetables, même sans réseau.")
                }
                privacySection
                recruitmentSection
                aboutSection
            }
            .scrollContentBackground(.hidden)
            .background(EFColorToken.bg.color)
            .navigationTitle("Profil")
            .onChange(of: lead) { notificationsModel.reschedule() }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
        }
        .task { measuresAudience = await environment.audience.isEnabled }
        .task(id: scenePhase) {
            // Back from Réglages: the status may have changed.
            if scenePhase == .active { status = await NotificationsModel.status() }
        }
        // The number of requests waiting follows the account and the app coming back.
        .task(id: "\(scenePhase)\(account.session?.userId ?? "")") {
            await environment.friends.load()
            await environment.findability.load()
        }
        #if DEBUG
        // Debug builds only: `-showSignIn YES`, `-confirmDeletion YES` (screenshots).
        .onAppear {
            showsSignIn = UserDefaults.standard.bool(forKey: "showSignIn")
            confirmsDeletion = UserDefaults.standard.bool(forKey: "confirmDeletion")
        }
        #endif
        .sheet(isPresented: $showsSignIn) { SignInSheet() }
        .sheet(item: $safariURL) { item in SafariView(url: item.url).ignoresSafeArea() }
        .confirmationDialog("Supprimer ton compte ?", isPresented: $confirmsDeletion, titleVisibility: .visible) {
            Button("Supprimer mon compte", role: .destructive) { run(account.deleteAccount) }
        } message: {
            Text("Ton profil, tes amis, tes invitations, tes « J'y vais ! », tes favoris, tes concerts cochés "
                + "et les fiches gardées hors ligne sur ce téléphone seront effacés. C'est définitif.")
        }
    }

    @ViewBuilder private var accountSection: some View {
        Section {
            if let session = account.session {
                LabeledContent("Connecté avec", value: session.provider == .apple ? "Apple" : "E-mail")
                if let email = session.email { LabeledContent("E-mail", value: email) }
                Button("Se déconnecter") { run(account.signOut) }
                Button("Supprimer mon compte", role: .destructive) { confirmsDeletion = true }
            } else {
                Button("Se connecter") { showsSignIn = true }
            }
        } header: {
            Text("Compte")
        } footer: {
            if let accountError {
                Text(accountError)
                    .onAppear { AccessibilityNotification.Announcement(accountError).post() }
            } else if account.session == nil {
                Text("Facultatif : tes favoris et tes concerts cochés marchent sans compte.")
            }
        }
    }

    private var favoriteRemindersSection: some View {
        @Bindable var model = notificationsModel
        return Section {
            Toggle("J-7", isOn: $model.preferences.festivalJ7)
            Toggle("J-1", isOn: $model.preferences.festivalJ1)
        } header: {
            Text("Festivals favoris")
        } footer: {
            Text("À 10 h, une semaine puis la veille du début de chaque festival favori.")
        }
    }

    private var socialSection: some View {
        @Bindable var model = notificationsModel
        return Section {
            Toggle("Invitations", isOn: $model.preferences.invitations)
            Toggle("Amis", isOn: $model.preferences.friends)
        } header: {
            Text("Social")
        } footer: {
            Text("Une invitation reçue ou acceptée, une demande d'ami reçue ou acceptée.")
        }
    }

    private var concertsBinding: Binding<Bool> {
        Binding { notificationsModel.preferences.concerts } set: { notificationsModel.preferences.concerts = $0 }
    }

    private var articlesSection: some View {
        Section {
            ForEach(ArticlesModel.chips.filter { $0.category != nil }, id: \.label) { chip in
                if let category = chip.category { Toggle(chip.label, isOn: following(category)) }
            }
        } header: {
            Text("Nouveaux articles")
        } footer: {
            Text("Une notification quand le site publie dans ces rubriques.")
        }
    }

    private func following(_ category: Article.Category) -> Binding<Bool> {
        Binding {
            notificationsModel.preferences.articleCategories.contains(category)
        } set: { isOn in
            if isOn {
                notificationsModel.preferences.articleCategories.insert(category)
            } else {
                notificationsModel.preferences.articleCategories.remove(category)
            }
        }
    }

    private var privacySection: some View {
        Section("Confidentialité") {
            ShareLink(
                item: DataExportFile { [account] in try await account.exportFile() },
                preview: SharePreview("Mes données Esprit Festivalier")
            ) {
                Text("Exporter mes données")
            }
            LabeledContent("Synchronisation", value: syncText)
            // The switch alone is the control (label hidden): a tap on the row's text does not flip it.
            HStack {
                Text("Mesure d'audience anonyme").accessibilityHidden(true)
                Spacer()
                Toggle("Mesure d'audience anonyme", isOn: audienceBinding).labelsHidden()
                    .accessibilityIdentifier("profile.audience.toggle")
            }
            Text("Anonyme, sans identifiant : elle aide la rédaction à savoir ce qui vous plaît.")
                .font(.footnote)
                .foregroundStyle(EFTextColor.muted.color)
                .accessibilityIdentifier("profile.audience.caption")
            // Only with a profile: the screen of the friends says which state it is in.
            if environment.friends.screen == .list || environment.friends.screen == .noFriends {
                FindabilityRows(model: environment.findability, isDemo: environment.isDemo)
            }
        }
    }

    private var audienceBinding: Binding<Bool> {
        Binding { measuresAudience } set: { isOn in
            measuresAudience = isOn
            Task { try? await environment.audience.setEnabled(isOn) }
        }
    }

    private var recruitmentSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text("Tu vis les festivals de l'intérieur ?")
                    .font(.footnote)
                    .foregroundStyle(EFTextColor.muted.color)
                Button("Rejoindre la rédaction") { safariURL = SafariItem(url: SiteLink.recruitmentsAddress) }
                    .buttonStyle(.borderless)
                    .font(.footnote)
                    .accessibilityIdentifier("profile.recruitment.link")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("profile.recruitment")
        }
    }

    private var aboutSection: some View {
        Section {
            Text("Esprit Festivalier, le média des festivals par ceux qui les vivent.")
                .accessibilityIdentifier("profile.about.editorial")
            Text(AppVersion.label(
                version: bundleValue("CFBundleShortVersionString"), build: bundleValue("CFBundleVersion")
            ))
                .accessibilityIdentifier("profile.about.version")
            Button("esprit-festivalier.fr") {
                if let url = URL(string: "https://\(SiteLink.siteHost)/") { safariURL = SafariItem(url: url) }
            }
            .accessibilityIdentifier("profile.about.siteLink")
            Text("Code source public, tous droits réservés")
                .foregroundStyle(EFTextColor.muted.color)
                // On a row, not on the Section: there it would replace the heading's own label.
                .accessibilityIdentifier("profile.about")
        } header: {
            Text("À propos").textCase(nil)
        }
    }

    private var syncText: String {
        switch account.syncStatus {
        case .none: ""
        case .unavailable: "Pas encore disponible"
        case .synced(let date): date.formatted(.relative(presentation: .named))
        }
    }

    private func bundleValue(_ key: String) -> String? { Bundle.main.infoDictionary?[key] as? String }

    /// A failed account action leaves a short message under the section.
    private func run(_ action: @escaping () async throws -> Void) {
        accountError = nil
        Task {
            do { try await action() } catch { accountError = "Impossible pour l'instant, réessaie." }
        }
    }

    /// UX P5 step 2: the state, and the way to change it.
    @ViewBuilder private var notifications: some View {
        LabeledContent("Autorisation", value: statusText)
        switch status {
        case .notDetermined:
            Button("Activer") {
                Task {
                    await notificationsModel.requestAuthorization()
                    status = await NotificationsModel.status()
                }
            }
        case .denied:
            Button("Ouvrir Réglages") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
        default:
            EmptyView()
        }
    }

    private var statusText: String {
        switch status {
        case .none: ""
        case .notDetermined: "Pas encore activées"
        case .denied: "Désactivées dans Réglages"
        default: "Activées"
        }
    }
}

extension View {
    /// The top-right « Profil » button of a tab root: opens E12 as a sheet.
    func profileButton(_ environment: AppEnvironment) -> some View { modifier(ProfileButton(environment: environment)) }
}

private struct ProfileButton: ViewModifier {
    let environment: AppEnvironment
    @State private var isShown = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isShown = true } label: {
                        Label("Profil", systemImage: "person.crop.circle").labelStyle(.iconOnly)
                    }
                }
            }
            .sheet(isPresented: $isShown) { ProfileView(environment: environment) }
    }
}
