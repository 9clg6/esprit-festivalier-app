import EFData
import EFDesign
import EFDomain
import SwiftUI
import UIKit

enum AppTab: CaseIterable {
    case home, festivals, mine, articles, friends

    var title: String {
        switch self {
        case .home: "Accueil"
        case .festivals: "Festivals"
        case .mine: "Mes festivals"
        case .articles: "Articles"
        case .friends: "Amis"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house"
        case .festivals: "magnifyingglass"
        case .mine: "heart"
        case .articles: "newspaper"
        case .friends: "person.2"
        }
    }
}

/// E15 on the first launch, then the five tabs (UX doc, "Navigation").
struct RootView: View {
    let environment: AppEnvironment
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(PicksModel.leadKey) private var lead = ReminderLead.default.rawValue
    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false
    // ponytail: `-initialTab festivals|friends` launch argument lets simulator runs start on any tab.
    @State private var tab = AppTab.allCases.first {
        "\($0)" == UserDefaults.standard.string(forKey: "initialTab")
    } ?? .home
    @State private var festivalsPeriod: FestivalFilter.Period?
    /// Opened by a tapped notification.
    @State private var openedArticle: Article?
    @State private var openedFestival: Festival.ID?
    /// Asked by a section link in an article.
    @State private var requestedCategory: Article.Category?
    /// The friend link sheet (STORY-074). Any other sheet is closed first, the tabs keep their state.
    @State private var showsLink = false
    /// The notice of a festival link that leads nowhere (STORY-085), and the festival E5 is asked to open.
    @State private var showsFestivalNotice = false
    @State private var requestedFestival: Festival.ID?

    var body: some View {
        Group {
            if hasSeenWelcome {
                tabs
            } else {
                WelcomeView {
                    tab = .festivals
                    hasSeenWelcome = true
                }
            }
        }
        .background(EFColorToken.bg.color.ignoresSafeArea())
        .overlay(alignment: .top) { saveError.allowsHitTesting(false) }
        .animation(reduceMotion ? nil : .default, value: environment.favorites.saveError)
        .environment(environment.favorites)
        // One light haptic per favorite added, from the heart, a swipe or the VoiceOver action.
        .sensoryFeedback(.impact(weight: .light), trigger: environment.favorites.additions)
        .environment(environment.social)
        .environment(environment.friends)
        .environment(environment.invitations)
        .environment(environment.picks)
        .environment(environment.account)
        .environment(environment.notifications)
        .confirmationDialog(
            "Retirer des favoris ?",
            isPresented: Binding(
                get: { environment.favorites.removalAsked != nil },
                set: { if !$0 { environment.favorites.removalAsked = nil } }
            ),
            titleVisibility: .visible, presenting: environment.favorites.removalAsked
        ) { id in
            Button("Retirer", role: .destructive) { Task { await environment.social.removeFavoriteAndGoing(id) } }
            Button("Annuler", role: .cancel) {}
        } message: { _ in
            Text("Tu y vas : « J'y vais » sera retiré aussi.")
        }
        .sheet(isPresented: Binding(
            get: { environment.notifications.asksPermission },
            set: { environment.notifications.asksPermission = $0 }
        )) { notificationsSheet }
        .task { await environment.favorites.load() }
        .task { await environment.picks.load() }
        .task { await environment.social.load() }
        .task { await environment.account.load() }
        // Again once the account is known, and when the app comes back.
        .task(id: "\(scenePhase)\(environment.account.session?.userId ?? "")") {
            await environment.invitations.load()
        }
        .task { await environment.notifications.checkArticles() }
        .task(id: "\(scenePhase)\(environment.account.session?.userId ?? "")") {
            if scenePhase == .active { await environment.notifications.checkSocial() }
        }
        // A friend link, from the camera or a message (STORY-074).
        .onOpenURL { url in Task { await openLink(url) } }
        .sheet(
            isPresented: Binding(
                get: { showsLink && environment.linkOpener.outcome != nil },
                set: { if !$0 { showsLink = false; environment.linkOpener.dismiss() } }),
            onDismiss: { Task { await environment.friends.load() } },
            content: { FriendLinkSheet(environment: environment) })
        .sheet(
            isPresented: Binding(
                get: { showsFestivalNotice && environment.festivalOpener.notice != nil },
                set: { if !$0 { showsFestivalNotice = false; environment.festivalOpener.dismiss() } }),
            content: { FestivalLinkNoticeSheet(environment: environment) })
        #if DEBUG
        // Debug builds only: `-openURL <url>` hands the URL to the app as `onOpenURL` does, or opens a site article
        // (UI tests, screenshots).
        .task {
            if let text = UserDefaults.standard.string(forKey: "openURL"), let url = URL(string: text) {
                if ArticleKey(numbered: url) != nil {
                    // A site article address opens its reader (E11).
                    hasSeenWelcome = true
                    tab = .articles
                    openedArticle = .stub(url)
                } else {
                    await openLink(url)
                }
            }
        }
        #endif
        .onChange(of: scenePhase) {
            switch scenePhase {
            case .active:
                // The next reminders take the places of those already shown (64 at most).
                environment.notifications.reschedule()
                Task { await environment.notifications.checkArticles() }
                Task { try? await environment.audience.flush() }
            case .background:
                environment.notifications.scheduleRefresh()
            default:
                break
            }
        }
        // initial: a tap that launched the app is set before the first render.
        .onChange(of: environment.notifications.opened, initial: true) { open(environment.notifications.opened) }
    }

    /// E14, once, on the first pick or favorite (UX P5): one sheet for the whole app.
    private var notificationsSheet: some View {
        PermissionSheet(
            systemImage: "bell.badge.fill", title: "Ne rate rien",
            examples: [
                "Les nouvelles programmations du site", "J-7 et J-1 avant tes festivals favoris",
                "Un rappel \(lead) min avant chaque concert coché"
            ],
            onActivate: environment.notifications.enable,
            onLater: { environment.notifications.asksPermission = false }
        )
    }

    /// The friend and festival links never overlap: the first opener that handles the URL opens it.
    private func openLink(_ url: URL) async {
        if FestivalLinkOpener.handles(url) { await openFestivalLink(url) } else { await openFriendLink(url) }
    }

    private func openFestivalLink(_ url: URL) async {
        let opener = environment.festivalOpener
        guard await opener.open(url) else { return }
        hasSeenWelcome = true
        await dismissPresentedSheets()
        if let id = opener.festivalId {
            tab = .festivals
            requestedFestival = id
            opener.dismiss()
        } else {
            showsFestivalNotice = true
        }
    }

    private func openFriendLink(_ url: URL) async {
        let wasShowing = showsLink
        if await environment.linkOpener.open(url) {
            hasSeenWelcome = true
            tab = .friends
            // A sheet cannot be presented over another: close the whole chain (E19, E21, Profil...) first.
            if !wasShowing {
                await dismissPresentedSheets()
                showsLink = true
            }
        }
    }

    /// Dismisses what is presented from the root, and returns once it is gone.
    private func dismissPresentedSheets() async {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        guard let root = scene?.keyWindow?.rootViewController, root.presentedViewController != nil else { return }
        await withCheckedContinuation { continuation in
            root.dismiss(animated: true) { continuation.resume() }
        }
    }

    /// A tapped notification: the article (E11), the Articles tab for a summary, or the festival (E5).
    private func open(_ opened: NotificationsModel.Opened?) {
        guard let opened else { return }
        hasSeenWelcome = true
        switch opened {
        case .article(let article):
            tab = .articles
            openedArticle = article
        case .articles:
            tab = .articles
        case .festival(let id):
            tab = .mine
            openedFestival = id
        case .friends:
            tab = .friends
        }
        environment.notifications.opened = nil
    }

    @ViewBuilder private var saveError: some View {
        if let message = environment.favorites.saveError {
            Text(message)
                .efText(.strongLabel)
                .foregroundStyle(EFTextColor.onFill.color)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(EFColorToken.deep.color, in: Capsule())
                .padding(.top, 8)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                .onAppear { AccessibilityNotification.Announcement(message).post() }
        }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                content(for: tab)
                    .tabItem { Label(tab.title, systemImage: tab.symbol) }
                    .badge(tab == .friends ? environment.friends.pendingRequestCount : 0)
                    .tag(tab)
            }
        }
        .tint(EFColorToken.accentFill.color)
        // The badge of Amis follows the account and the app coming back.
        .task(id: "\(scenePhase)\(environment.account.session?.userId ?? "")") { await environment.friends.load() }
        .environment(\.showCategory) { category in
            requestedCategory = category
            tab = .articles
        }
        .environment(\.showFriends) { tab = .friends }
    }

    @ViewBuilder private func content(for tab: AppTab) -> some View {
        switch tab {
        case .home:
            HomeView(environment: environment) { period in
                festivalsPeriod = period
                self.tab = .festivals
            } showArticles: {
                self.tab = .articles
            }
        case .festivals:
            FestivalListView(
                environment: environment, requestedPeriod: $festivalsPeriod, requestedFestival: $requestedFestival)
        case .articles:
            ArticlesView(environment: environment, opened: $openedArticle, requestedCategory: $requestedCategory)
        case .mine:
            MyFestivalsView(environment: environment, opened: $openedFestival) { self.tab = .festivals }
        case .friends:
            NavigationStack { FriendsView(environment: environment).profileButton(environment) }
        }
    }
}
