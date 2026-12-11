import EFData
import EFDesign
import EFDomain
import Observation
import SafariServices
import SwiftUI

@MainActor @Observable
final class FestivalDetailModel {
    enum State {
        case loading
        case loaded(FestivalDetail, lineup: [Artist])
        case failed
    }

    private(set) var state = State.loading
    private let id: Festival.ID
    private let festivals: any FestivalSource
    private let artists: any ArtistSource

    init(id: Festival.ID, festivals: any FestivalSource, artists: any ArtistSource) {
        self.id = id
        self.festivals = festivals
        self.artists = artists
    }

    func load() async {
        do {
            let detail = try await festivals.festival(id: id)
            // A lineup that cannot load is hidden, like an empty one.
            let artistIds = detail.performances.sorted { $0.start < $1.start }.map(\.artistId)
            let known = Dictionary(
                ((try? await artists.artists(ids: artistIds)) ?? []).map { ($0.id, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            var seen = Set<Artist.ID>()
            let lineup = artistIds.filter { seen.insert($0).inserted }.compactMap { known[$0] }
            state = .loaded(detail, lineup: lineup)
        } catch is CancellationError {
            // Leaving the screen cancels the load.
        } catch {
            state = .failed
        }
    }
}

/// E5: festival detail, loaded through the `FestivalSource`.
struct FestivalDetailView: View {
    @Environment(FavoritesModel.self) private var favorites
    @Environment(SocialModel.self) private var social
    @Environment(AccountModel.self) private var account
    @Environment(InvitationsModel.self) private var invitations
    @State private var model: FestivalDetailModel
    @State private var inviting: InviteTarget?
    /// The « Articles » section's list, once the festival is known and has a page on the site.
    @State private var articles: ArticleListModel?
    /// The offline copy of a favorite's image, shown instead of the network one.
    @State private var storedImage: UIImage?
    /// The festival's contest, if it has one (STORY-046).
    @State private var contest: Contest?
    @State private var contestJoined = false

    private let id: Festival.ID
    private let isDemo: Bool
    private let environment: AppEnvironment

    init(id: Festival.ID, environment: AppEnvironment) {
        self.id = id
        self.environment = environment
        isDemo = environment.isDemo
        _model = State(initialValue: FestivalDetailModel(
            id: id, festivals: environment.festivals, artists: environment.artists
        ))
    }

    private func loadArticles() async {
        guard articles == nil, case .loaded(let detail, _) = model.state,
              let slug = detail.festival.siteSlug else { return }
        let list = ArticleListModel(
            ref: .festival(slug: slug), title: detail.festival.name, source: environment.articleLists)
        articles = list
        await list.load()
        environment.knownAuthors.learn(list.articles)
    }

    private var loadedFestival: Festival? {
        if case .loaded(let detail, _) = model.state { detail.festival } else { nil }
    }

    private func loadContestJoined() async {
        guard let contest, let userId = account.session?.userId else { return contestJoined = false }
        contestJoined = await environment.contestStore.participation(contestId: contest.id, accountId: userId) != nil
    }

    private func shareText(_ festival: Festival) -> String {
        FestivalShare.text(
            for: festival, dates: festival.whenText,
            isGoing: social.isGoing(festival.id))
    }

    var body: some View {
        Group {
            switch model.state {
            case .loading:
                ScrollView { FestivalDetailSkeleton() }
            case .failed:
                EmptyState(
                    systemImage: "wifi.exclamationmark", title: "Impossible de charger ce festival",
                    message: "Vérifie ta connexion, puis réessaie.", actionTitle: "Réessayer"
                ) { Task { await model.load() } }
                .frame(maxHeight: .infinity)
            case .loaded(let detail, let lineup):
                FestivalDetailContent(
                    detail: detail,
                    sheet: social.sheet(
                        for: detail, artists: lineup, invitation: invitations.banner(for: id),
                        calendar: AppEnvironment.calendar),
                    invitation: invitations.banner(for: id),
                    isDemo: isDemo, storedImage: storedImage,
                    isAvailableOffline: favorites.offlineIDs.contains(id),
                    articles: articles, contest: contest, contestJoined: contestJoined,
                    isFavorite: favorites.contains(id), toggleFavorite: { favorites.toggle(id) },
                    shareText: shareText(detail.festival),
                    toggleGoing: { [social] in Task { await social.setGoing(!social.isGoing(id), festival: id) } },
                    track: { [audience = environment.audience, id] kind in
                        Task { try? await audience.record(kind, festival: id, at: .now) }
                    },
                    answer: { [invitations] card, accepts in
                        Task { if accepts { await invitations.accept(card) } else { await invitations.decline(card) } }
                    },
                    invite: social.canInvite(to: detail.festival)
                        ? { inviting = InviteTarget(festival: detail.festival) } : nil
                )
            }
        }
        .background(EFColorToken.bg.color)
        // Inline: the next screen's back button reads « ‹ Hellfest ». The bar itself shows once the hero scrolls away.
        .navigationTitle(loadedFestival?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let festival = loadedFestival {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: shareText(festival)) { Label("Partager", systemImage: "square.and.arrow.up") }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                FavoriteButton(isFavorite: favorites.contains(id)) { favorites.toggle(id) }
            }
        }
        .task {
            await model.load()
            if case .loaded = model.state {
                try? await environment.audience.record(.festivalView, festival: id, at: .now)
            }
            #if DEBUG
            // Debug builds only: `-openInvite YES` opens E21 on this festival (screenshots).
            if UserDefaults.standard.bool(forKey: "openInvite"), case .loaded(let detail, _) = model.state {
                // `-seedGoing` may still be running: ask again for a few seconds.
                for _ in 0..<10 where inviting == nil {
                    await social.load()
                    if social.canInvite(to: detail.festival) { inviting = InviteTarget(festival: detail.festival) }
                    try? await Task.sleep(for: .milliseconds(500))
                }
            }
            #endif
            contest = try? await environment.contests.contests().first { $0.festivalId == id }
            await loadArticles()
        }
        // Again once the account is known: the friends who go come with it.
        .task(id: account.session?.userId) {
            await social.load()
            await social.loadParticipants(of: id)
        }
        // Again when back from the contest screen: « Tu participes ».
        .task(id: "\(contest?.id ?? "")\(account.session?.userId ?? "")") { await loadContestJoined() }
        .onAppear { Task { await loadContestJoined() } }
        .inviteSheet($inviting, environment: environment)
        .task(id: favorites.offlineIDs.contains(id)) {
            storedImage = await favorites.offlineImage(id).flatMap(UIImage.init(data:))
        }
    }
}

private struct FestivalDetailSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SkeletonBlock(cornerRadius: 0).frame(height: 300)
            SkeletonBlock().frame(width: 120, height: 14).padding(.top, 8)
            SkeletonBlock().frame(height: 32)
            SkeletonBlock().frame(width: 200, height: 16)
            SkeletonBlock(cornerRadius: 25).frame(height: 50).padding(.top, 8)
            SkeletonBlock().frame(height: 80)
        }
        .padding(.bottom, 16)
        .ignoresSafeArea(edges: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Chargement")
    }
}

struct SafariItem: Identifiable {
    let url: URL
    var id: URL { url }
}

struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

#Preview("Light") { FestivalDetailPreview() }
#Preview("Dark") { FestivalDetailPreview().preferredColorScheme(.dark) }
#Preview("AX3") { FestivalDetailPreview().dynamicTypeSize(.accessibility3) }

private struct FestivalDetailPreview: View {
    private let environment = AppEnvironment(kind: .mock)

    var body: some View {
        NavigationStack {
            FestivalDetailView(id: "eurockeennes", environment: environment)
        }
        .environment(environment.favorites)
        .environment(environment.social)
        .environment(environment.account)
        .environment(environment.invitations)
    }
}
