import EFData
import EFDesign
import EFDomain
import SwiftUI

/// E18: requests, friends, requests sent, blocked people (STORY-072). The model is shared with E12's badge.
struct FriendsView: View {
    private struct OpenedPerson: Identifiable {
        let person: Person
        var id: String { person.profile.id }
    }

    private struct OpenedFestival: Identifiable { let id: Festival.ID }

    let environment: AppEnvironment
    @Environment(FriendsModel.self) private var model
    @Environment(AccountModel.self) private var account
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var opened: OpenedPerson?
    @State private var showsSignIn = false
    @State private var showsProfileForm = false
    @State private var showsAddFriend = false
    @State private var me: MyProfile?
    @State private var overview: FriendsOverview?
    @State private var openedFestival: OpenedFestival?
    @State private var loadedAt: Date?
    #if DEBUG
    @State private var openedDebugSheets = false
    #endif

    var body: some View {
        content
            .background(EFColorToken.bg.color)
            .navigationTitle("Amis")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .top, spacing: 0) { banners }
            .task(id: "\(scenePhase)\(account.session?.userId ?? "")") { await refresh() }
            .sheet(item: $opened) { item in
                PersonSheetView(person: item.person, environment: environment)
                    .onDisappear { Task { await refresh() } }
            }
            .addFriendSheet($showsAddFriend, environment: environment, button: model.canAddFriend) { await refresh() }
            .sheet(item: $openedFestival) { FestivalDetailSheet(id: $0.id, environment: environment) }
            .sheet(isPresented: $showsSignIn) { SignInSheet() }
            .sheet(isPresented: $showsProfileForm) {
                ProfileFormView(service: environment.socialService, existing: me) { saved in
                    if me == nil { environment.notifications.offerPermission() }
                    me = saved
                    Task { await refresh() }
                }
            }
            .confirmsSocialPrompt(
                model.pendingPrompt, confirm: { await model.confirmPrompt() }, cancel: { model.cancelPrompt() })
    }

    private func refresh() async {
        #if DEBUG
        defer { openDebugSheets() }
        #endif
        await model.load()
        if !model.isOffline { loadedAt = appNow() }
        me = try? await environment.socialService.me()
        await loadOverview()
    }

    /// « On y va ensemble » and the friends' summers: what each friend goes to, against the catalogue.
    private func loadOverview() async {
        let service = environment.socialService
        guard !model.friends.isEmpty, let catalog = try? await environment.festivals.festivals(updatedSince: nil)
        else { return overview = nil }
        let mine = (try? await service.going())?.filter { !$0.deleted }.map(\.festivalId) ?? []
        var theirs: [SocialProfile.ID: [Festival.ID]] = [:]
        let friends = model.friends.map(\.profile)
        for friend in friends { theirs[friend.id] = (try? await service.festivals(of: friend.id)) ?? [] }
        overview = FriendsOverview(
            friends: friends, festivalIDs: theirs, myGoing: Set(mine), catalog: catalog, now: appNow(),
            calendar: AppEnvironment.calendar)
    }

    #if DEBUG
    /// Debug builds only: `-openProfileForm YES`, `-openAddFriend YES`, `-openPerson friend|request|stranger`.
    private func openDebugSheets() {
        let defaults = UserDefaults.standard
        // The account may not be known yet: wait for the first lists.
        let waitsForFriends = defaults.string(forKey: "openPerson") != nil && model.friends.isEmpty
        guard !openedDebugSheets, !waitsForFriends else { return }
        openedDebugSheets = true
        if defaults.bool(forKey: "openProfileForm") { showsProfileForm = true }
        if defaults.bool(forKey: "openAddFriend") { showsAddFriend = true }
        switch defaults.string(forKey: "openPerson") {
        case "friend":
            let wanted = defaults.string(forKey: "openPersonId")
            let friend = model.friends.first { $0.profile.id == wanted } ?? model.friends.first
            opened = friend.map { OpenedPerson(person: Person(profile: $0.profile, relation: .friend)) }
        case "request":
            opened = model.requests.first.map {
                OpenedPerson(person: Person(profile: $0.from, relation: .requestReceived))
            }
        default: break
        }
    }
    #endif

    // MARK: States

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
            empty(
                "wifi.exclamationmark", "Impossible de charger tes amis", "Vérifie ta connexion, puis réessaie.",
                "Réessayer") { Task { await refresh() } }
        case .signedOut:
            empty(
                "person.2", "Retrouve tes amis en festival", "Connecte-toi pour voir tes amis et leurs demandes.",
                "Se connecter") { showsSignIn = true }
        case .noProfile:
            empty(
                "person.crop.circle.badge.plus", "Choisis un pseudo pour ajouter des amis",
                "Tes amis te trouveront avec ce pseudo.", "Créer mon profil") { showsProfileForm = true }
        case .noFriends:
            empty(
                "person.2", "Ajoute tes amis pour voir qui va où", "Tu verras ici les festivals où ils vont.",
                "Ajouter un ami") { showsAddFriend = true }
        case .list:
            list
        }
    }

    private func empty(
        _ image: String, _ title: String, _ message: String, _ action: String? = nil, run: (() -> Void)? = nil
    ) -> some View {
        ScrollView {
            EmptyState(systemImage: image, title: title, message: message, actionTitle: action, action: run)
                .padding(.top, 48)
        }
    }

    @ViewBuilder private var banners: some View {
        if model.isOffline || model.message != nil {
            VStack(spacing: 0) {
                if model.isOffline, let loadedAt { OfflineBanner(cachedAt: loadedAt) }
                if let message = model.message {
                    Text(message)
                        .efText(.bodySecondary)
                        .foregroundStyle(EFTextColor.ink.color)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(EFColorToken.sun.color.opacity(0.35))
                        .onAppear { AccessibilityNotification.Announcement(message).post() }
                }
            }
        }
    }

    // MARK: The list

    private var list: some View {
        List {
            if !model.requests.isEmpty {
                Section {
                    ForEach(model.requests) { requestRow($0) }
                } header: {
                    header("DEMANDES", model.requests.count)
                }
            }
            if let together = overview?.together, !together.isEmpty {
                Section {
                    TogetherCarousel(cards: together) { openedFestival = OpenedFestival(id: $0) }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                } header: {
                    SectionHeader("On y va ensemble").textCase(nil)
                }
            }
            if !model.friends.isEmpty {
                Section { ForEach(model.friends, id: \.profile.id) { friendRow($0) } } header: {
                    SectionHeader(overview?.friendsTitle ?? "Mes amis (\(model.friends.count))").textCase(nil)
                        .accessibilityIdentifier("friends.title")
                }
            }
            if !model.sent.isEmpty {
                Section { ForEach(model.sent, id: \.profile.id) { sentRow($0) } } header: {
                    header("ENVOYÉES", model.sent.count)
                }
            }
            if !model.blocked.isEmpty {
                Section { ForEach(model.blocked) { blockedRow($0) } } header: {
                    header("PERSONNES BLOQUÉES", model.blocked.count)
                }
            }
            Section {
                if let me { profileRow(me) }
            } footer: {
                if let caption = model.demoCaption { DemoCaption(text: caption).padding(.top, 4) }
            }
        }
        .scrollContentBackground(.hidden)
        .refreshable { await refresh() }
    }

    private func header(_ title: String, _ count: Int) -> some View {
        SectionHeader("\(title) (\(count))").textCase(nil)
    }

}

extension FriendsView {
    private func requestRow(_ request: FriendRequest) -> some View {
        let profile = request.from
        return VStack(alignment: .leading, spacing: 8) {
            personButton(Person(profile: profile, relation: .requestReceived))
            Text(Self.viaText(request.via))
                .efText(.bodySecondary)
                .foregroundStyle(EFTextColor.ink2.color)
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            layout {
                PrimaryButton("Accepter") { Task { await model.answer(request, accept: true) } }
                    .accessibilityLabel("Accepter \(profile.displayName)")
                SecondaryButton("Refuser") { Task { await model.answer(request, accept: false) } }
                    .accessibilityLabel("Refuser \(profile.displayName)")
            }
        }
        .padding(.vertical, 4)
        .listRowBackground(EFColorToken.card.color)
    }

    private func friendRow(_ friend: Friend) -> some View {
        let person = Person(profile: friend.profile, relation: .friend)
        let line = overview?.rows.first { $0.friend.id == friend.profile.id }?.line ?? "@\(friend.profile.pseudo.value)"
        return Button { opened = OpenedPerson(person: person) } label: {
            FriendSummaryRow(name: friend.profile.displayName, line: line)
        }
        .buttonStyle(.plain)
            .swipeActions {
                Button("Retirer", role: .destructive) { model.askRemove(friend) }
            }
            .accessibilityAction(named: "Retirer") { model.askRemove(friend) }
            .listRowBackground(EFColorToken.card.color)
    }

    private func sentRow(_ person: Person) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            personButton(person)
            Text("Demande envoyée")
                .efText(.bodySecondary)
                .foregroundStyle(EFTextColor.ink2.color)
        }
        .swipeActions {
            Button("Annuler") { Task { await model.cancelRequest(to: person.profile.id) } }
                .tint(EFColorToken.deep.color)
        }
        .accessibilityAction(named: "Annuler la demande") { Task { await model.cancelRequest(to: person.profile.id) } }
        .listRowBackground(EFColorToken.card.color)
    }

    private func blockedRow(_ profile: SocialProfile) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PersonRow(name: profile.displayName, pseudo: profile.pseudo.value)
            SecondaryButton("Débloquer") { Task { await model.unblock(profile.id) } }
                .accessibilityLabel("Débloquer \(profile.displayName)")
        }
        .padding(.vertical, 4)
        .listRowBackground(EFColorToken.card.color)
    }

    private func profileRow(_ me: MyProfile) -> some View {
        Button { showsProfileForm = true } label: {
            HStack {
                Text("Mon profil").efText(.body).foregroundStyle(EFTextColor.ink.color)
                Spacer()
                Text("@\(me.profile.pseudo.value)").efText(.bodySecondary).foregroundStyle(EFTextColor.muted.color)
                chevron
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Mon profil, arobase \(me.profile.pseudo.value)")
        .listRowBackground(EFColorToken.card.color)
    }

    /// One tap on the row opens E20; the row reads as one element.
    private func personButton(_ person: Person) -> some View {
        Button { opened = OpenedPerson(person: person) } label: {
            HStack {
                PersonRow(name: person.profile.displayName, pseudo: person.profile.pseudo.value)
                chevron
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(EFTextColor.muted.color)
            .accessibilityHidden(true)
    }

    private static func viaText(_ via: FriendRequest.Via) -> String {
        switch via {
        case .link: "t'a trouvé par ton lien"
        case .pseudo: "t'a trouvé par ton pseudo"
        case .phone: "t'a trouvé par ton numéro"
        }
    }
}
