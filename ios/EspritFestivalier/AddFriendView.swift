import EFData
import EFDesign
import EFDomain
import SwiftUI

/// E19 « Ajouter un ami »: « Mon QR » (STORY-074), « Pseudo » and « Numéro », with « Retrouver mes contacts » (073).
/// The address book is read only when « Retrouver mes contacts » is tapped.
struct AddFriendView: View {
    private enum Segment: String, CaseIterable { case mine = "Mon QR", pseudo = "Pseudo", number = "Numéro" }

    private struct OpenedPerson: Identifiable {
        let person: Person
        var id: String { person.profile.id }
    }

    let environment: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: AddFriendModel
    @State private var myLink: MyLinkModel
    @State private var showsSignIn = false
    @State private var showsProfileForm = false
    @State private var segment = Self.initialSegment
    @State private var query = Self.initialQuery
    @State private var numberText = ""
    @State private var showsPicker = false
    @State private var isFinding = false
    @State private var opened: OpenedPerson?

    init(environment: AppEnvironment) {
        self.environment = environment
        _model = State(initialValue: AddFriendModel(
            service: environment.socialService, contacts: environment.contacts, isDemo: environment.isDemo))
        _myLink = State(initialValue: MyLinkModel(
            service: environment.socialService, isDemo: environment.isDemo))
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Comment ajouter", selection: $segment) {
                        ForEach(Segment.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                }
                if let message = segment == .mine ? myLink.message : model.message {
                    Text(message)
                        .efText(.bodySecondary)
                        .foregroundStyle(EFTextColor.ink.color)
                        .listRowBackground(EFColorToken.sun.color.opacity(0.35))
                        .onAppear { AccessibilityNotification.Announcement(message).post() }
                }
                switch segment {
                case .mine:
                    MyLinkSections(
                        model: myLink, showsSignIn: { showsSignIn = true },
                        showsProfileForm: { showsProfileForm = true })
                case .pseudo: pseudoSections
                case .number: numberSections
                }
                if let caption = segment == .mine ? myLink.demoCaption : model.demoCaption {
                    DemoCaption(text: caption).listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(EFColorToken.bg.color)
            .navigationTitle("Ajouter un ami")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Fermer")
                }
            }
            .task { await environment.findability.load() }
            .task(id: environment.account.session?.userId) { await myLink.load() }
            .confirmsSocialPrompt(
                myLink.pendingPrompt, confirm: { await myLink.confirmReset() }, cancel: { myLink.cancelPrompt() })
            .sheet(isPresented: $showsSignIn) { SignInSheet() }
            .sheet(isPresented: $showsProfileForm) {
                ProfileFormView(service: environment.socialService, existing: nil) { _ in
                    Task { await myLink.load() }
                }
            }
            .task(id: query) { await model.search(pseudo: query) }
            .task(id: scenePhase) { if scenePhase == .active { model.refreshContactsAccess() } }
            .sheet(item: $opened) { item in
                PersonSheetView(person: item.person, environment: environment)
                    .onDisappear { Task { await model.search(pseudo: query) } }
            }
            .sheet(isPresented: $showsPicker) {
                ContactNumberPicker { number in
                    numberText = number
                    showsPicker = false
                }
                .ignoresSafeArea()
            }
            #if DEBUG
            .task {
                if let number = UserDefaults.standard.string(forKey: "addFriendNumber") {
                    numberText = number
                    await model.requestFriend(number: number)
                }
                if UserDefaults.standard.bool(forKey: "addFriendFind") { await find() }
            }
            #endif
        }
    }

    // MARK: Pseudo

    @ViewBuilder private var pseudoSections: some View {
        Section {
            HStack(spacing: 2) {
                Text("@").foregroundStyle(EFTextColor.muted.color).accessibilityHidden(true)
                TextField("pseudo", text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.asciiCapable)
                    .accessibilityLabel("Pseudo")
            }
            .efText(.body)
            .frame(minHeight: 44)
            .listRowBackground(EFColorToken.card.color)
        } footer: {
            Text("Écris au moins 3 caractères du pseudo.")
        }
        switch model.pseudoSearch {
        case .results(let rows):
            Section {
                ForEach(rows, id: \.person.profile.id) { row in
                    AddFriendRow(
                        row: row, open: { opened = OpenedPerson(person: $0) },
                        add: { Task { await model.add(row.person) } })
                }
            }
        case .empty(let text):
            EmptyState(
                systemImage: "magnifyingglass", title: "Aucun résultat",
                message: "Aucun pseudo ne commence par “\(text)”.")
                .listRowBackground(Color.clear)
        case .idle, .offline, .failed:
            EmptyView()
        }
        Section("Me trouver") { FindabilityRows(model: environment.findability, isDemo: environment.isDemo) }
            .listRowBackground(EFColorToken.card.color)
    }

    // MARK: Number

    @ViewBuilder private var numberSections: some View {
        Section {
            TextField("Numéro de téléphone", text: $numberText)
                .keyboardType(.phonePad)
                .textContentType(.telephoneNumber)
                .efText(.body)
                .frame(minHeight: 44)
                .listRowBackground(EFColorToken.card.color)
            Button("Choisir un contact") { showsPicker = true }
                .listRowBackground(EFColorToken.card.color)
        }
        Section {
            PrimaryButton("Demander en ami") { Task { await model.requestFriend(number: numberText) } }
                .disabled(numberText.trimmingCharacters(in: .whitespaces).isEmpty)
                .listRowBackground(Color.clear)
            if let answer = numberAnswer {
                Text(answer)
                    .efText(.body)
                    .foregroundStyle(EFTextColor.ink.color)
                    .listRowBackground(Color.clear)
                    .onAppear { AccessibilityNotification.Announcement(answer).post() }
            }
        } footer: {
            Text("""
                Pour ce champ et ce sélecteur, l'app ne lit pas ton carnet d'adresses : \
                elle reçoit seulement le numéro choisi.
                """)
        }
        contactsSection
        Section("Me trouver") { FindabilityRows(model: environment.findability, isDemo: environment.isDemo) }
            .listRowBackground(EFColorToken.card.color)
    }

    /// Never an answer about the number itself: only « sent », or what went wrong.
    private var numberAnswer: String? {
        switch model.numberRequest {
        case .sent: AddFriendModel.numberSentText
        case .invalid: "Ce numéro n'est pas valide. Exemple : 06 12 34 56 78."
        case .idle, .offline, .failed: nil
        }
    }

    // MARK: « Retrouver mes contacts »

    @ViewBuilder private var contactsSection: some View {
        Section {
            Text("""
                Compare une seule fois les numéros de tes contacts avec ceux des festivaliers qui veulent être trouvés \
                par leur numéro. Rien n'est gardé et personne n'est prévenu.
                """)
                .efText(.bodySecondary)
                .foregroundStyle(EFTextColor.ink2.color)
                .listRowBackground(Color.clear)
            SecondaryButton("Retrouver mes contacts") { Task { await find() } }
                .disabled(isFinding)
                .listRowBackground(Color.clear)
            if model.contactsAreLimited {
                Text("Tu n'as partagé qu'une partie de tes contacts : seuls ceux-là sont comparés.")
                    .efText(.bodySecondary)
                    .foregroundStyle(EFTextColor.ink2.color)
                    .listRowBackground(Color.clear)
            }
        } header: {
            SectionHeader("RETROUVER MES CONTACTS").textCase(nil)
        }
        switch model.contacts {
        case .denied:
            Section {
                Text(AddFriendModel.contactsDeniedExplanation)
                    .efText(.body)
                    .foregroundStyle(EFTextColor.ink.color)
                SecondaryButton("Ouvrir Réglages") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
            .listRowBackground(Color.clear)
        case .results(let rows):
            Section {
                ForEach(rows, id: \.person.profile.id) { row in
                    AddFriendRow(
                        row: row, open: { opened = OpenedPerson(person: $0) },
                        add: { Task { await model.addContact(row.person) } })
                }
            } header: {
                SectionHeader("TES CONTACTS SUR L'APP (\(rows.count))").textCase(nil)
            }
        case .noMatch:
            Text("Aucun de tes contacts n'est trouvable par son numéro pour l'instant.")
                .efText(.body)
                .foregroundStyle(EFTextColor.ink.color)
                .listRowBackground(Color.clear)
        case .failed:
            Text("Impossible de lire tes contacts. Réessaie.")
                .efText(.body)
                .foregroundStyle(EFTextColor.ink.color)
                .listRowBackground(Color.clear)
        case .notAsked, .offline:
            EmptyView()
        }
    }

    private func find() async {
        isFinding = true
        await model.findContacts()
        isFinding = false
    }
}

private extension AddFriendView {
    /// Debug builds only: `-addFriendSegment pseudo|number`, `-addFriendQuery lea`,
    /// `-addFriendNumber "06 39 98 10 02"`, `-addFriendFind YES` start E19 in a state (screenshots).
    private static var initialSegment: Segment {
        #if DEBUG
        switch UserDefaults.standard.string(forKey: "addFriendSegment") {
        case "number": .number
        case "pseudo": .pseudo
        default: UserDefaults.standard.string(forKey: "addFriendQuery") == nil ? .mine : .pseudo
        }
        #else
        .mine
        #endif
    }

    private static var initialQuery: String {
        #if DEBUG
        UserDefaults.standard.string(forKey: "addFriendQuery") ?? ""
        #else
        ""
        #endif
    }
}

extension View {
    /// E19 as a sheet, and the « ＋ » of E18 when `button`; `onDismiss` reloads what the screen shows.
    func addFriendSheet(
        _ isPresented: Binding<Bool>, environment: AppEnvironment, button: Bool = false,
        onDismiss: @escaping @MainActor () async -> Void
    ) -> some View {
        toolbar {
            if button {
                ToolbarItem(placement: .primaryAction) {
                    Button { isPresented.wrappedValue = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Ajouter un ami")
                }
            }
        }
        .sheet(isPresented: isPresented, onDismiss: { Task { await onDismiss() } }, content: {
            AddFriendView(environment: environment)
        })
    }
}
