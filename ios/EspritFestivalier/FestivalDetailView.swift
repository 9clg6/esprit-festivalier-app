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
                    detail: detail, lineup: lineup, isDemo: isDemo, storedImage: storedImage,
                    isAvailableOffline: favorites.offlineIDs.contains(id),
                    articles: articles,
                    goingBlock: social.block(for: detail.festival),
                    toggleGoing: { [social] in Task { await social.setGoing(!social.isGoing(id), festival: id) } },
                    invitation: invitations.banner(for: id),
                    answer: { [invitations] card, accepts in
                        Task { if accepts { await invitations.accept(card) } else { await invitations.decline(card) } }
                    },
                    invite: social.canInvite(to: detail.festival)
                        ? { inviting = InviteTarget(festival: detail.festival) } : nil
                )
            }
        }
        .background(EFColorToken.bg.color)
        .toolbar {
            if case .loaded(let detail, _) = model.state {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: FestivalShare.text(
                        for: detail.festival,
                        dates: FestivalDates.text(from: detail.festival.startDate, to: detail.festival.endDate),
                        isGoing: social.block(for: detail.festival)?.isGoing ?? false
                    )) { Label("Partager", systemImage: "square.and.arrow.up") }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                FavoriteButton(isFavorite: favorites.contains(id)) { favorites.toggle(id) }
            }
        }
        .task {
            await model.load()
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
            await loadArticles()
        }
        // Again once the account is known: the friends who go come with it.
        .task(id: account.session?.userId) {
            await social.load()
            await social.loadParticipants(of: id)
        }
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

private struct FestivalDetailContent: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.openURL) private var openURL
    @State private var safariURL: SafariItem?
    let detail: FestivalDetail
    let lineup: [Artist]
    let isDemo: Bool
    let storedImage: UIImage?
    let isAvailableOffline: Bool
    let articles: ArticleListModel?
    let goingBlock: GoingBlock?
    let toggleGoing: () -> Void
    /// Someone invites me here (FR-044): the banner above the block, `answer(card, true)` for « J'y vais ! ».
    let invitation: InvitationCardContent?
    let answer: (InvitationCardContent, Bool) -> Void
    /// « Inviter des amis »: nil unless I go and have a profile.
    let invite: (() -> Void)?

    private var festival: Festival { detail.festival }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                hero
                VStack(alignment: .leading, spacing: 24) {
                    header
                    actions
                    if let invitation { banner(invitation) }
                    if let goingBlock { goingSection(goingBlock) }
                    if !detail.performances.isEmpty {
                        NavigationLink(value: Route.timetable(festival.id)) {
                            Text("Timetable")
                                .efText(.strongLabel)
                                .foregroundStyle(EFTextColor.accentDark.color)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(EFColorToken.sky.color, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    if let summary = detail.summary, !summary.isEmpty {
                        section("À propos") { Text(summary).efText(.body).foregroundStyle(EFTextColor.ink.color) }
                    }
                    if !lineup.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            SectionHeader("Programmation", seeAllValue: Route.festivalLineup(festival.id))
                            if isDemo { DemoCaption() }
                            ForEach(lineup) { artist in
                                NavigationLink(value: Route.artist(artist.id)) { artistRow(artist) }
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                    if !detail.practicalInfo.isEmpty {
                        section("Infos pratiques") {
                            ForEach(detail.practicalInfo, id: \.self) { info in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(info.title).efText(.strongLabel).foregroundStyle(EFTextColor.ink.color)
                                    Text(info.text).efText(.body).foregroundStyle(EFTextColor.ink2.color)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                    if let articles, let slug = festival.siteSlug {
                        FestivalArticlesSection(model: articles, ref: .festival(slug: slug), name: festival.name)
                    }
                    if isAvailableOffline {
                        Label("Disponible hors ligne", systemImage: "checkmark.circle.fill")
                            .efText(.bodySecondary)
                            .foregroundStyle(EFTextColor.ink2.color)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .ignoresSafeArea(edges: .top)
        .sheet(item: $safariURL) { item in
            SafariView(url: item.url).ignoresSafeArea()
        }
    }

    // Decorative for VoiceOver: reading order is title, actions, content.
    private var hero: some View {
        Color(EFColorToken.thumb.color)
            .frame(height: 320)
            .overlay { heroImage }
            .clipped()
            .accessibilityHidden(true)
    }

    @ViewBuilder private var heroImage: some View {
        if let storedImage {
            heroPhoto(Image(uiImage: storedImage))
        } else {
            AsyncImage(url: festival.imageURL) { phase in
                if let image = phase.image {
                    heroPhoto(image)
                } else {
                    Image(systemName: "music.note").font(.largeTitle).foregroundStyle(EFTextColor.muted.color)
                }
            }
        }
    }

    private func heroPhoto(_ image: Image) -> some View {
        ZStack(alignment: .bottomLeading) {
            // The overlay takes the hero's size: the fill overflow is clipped, not laid out.
            Color.clear.overlay { image.resizable().scaledToFill() }.clipped()
            // Top scrim: status bar and back button; bottom scrim: the credit.
            HeroScrim(shadesBottom: true)
            if let credit = festival.imageCredit {
                Text("Photo : \(credit)")
                    .efText(.caption)
                    .foregroundStyle(EFTextColor.onFill.color)
                    .padding(.horizontal, 16).padding(.bottom, 10)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !festival.genres.isEmpty {
                Text(festival.genres.joined(separator: " · "))
                    .efText(.sectionHeader)
                    .foregroundStyle(EFTextColor.accentDark.color)
            }
            Text(festival.name)
                .efText(.title1)
                .foregroundStyle(EFTextColor.ink.color)
                .accessibilityAddTraits(.isHeader)
            Text("\(FestivalDates.text(from: festival.startDate, to: festival.endDate)) · \(festival.city)")
                .efText(.bodySecondary)
                .foregroundStyle(EFTextColor.ink2.color)
        }
        .accessibilityElement(children: .combine)
    }

    private var actions: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            if let url = TicketLink.url(for: festival) {
                PrimaryButton("Billets ↗\u{FE0E}") { safariURL = SafariItem(url: url) }
                    .accessibilityLabel("Billets, site externe")
            }
            SecondaryButton("Itinéraire") { openURL(Directions.appleMapsURL(for: festival)) }
        }
    }

    private func goingSection(_ block: GoingBlock) -> some View {
        section("Qui y va") {
            GoingButton(isGoing: block.isGoing, action: toggleGoing)
            if let invite { SecondaryButton("Inviter des amis", action: invite) }
            GoingSummaryView(block: block, festival: festival.id)
        }
    }

    private func banner(_ card: InvitationCardContent) -> some View {
        InvitationCard(
            names: card.inviters.map(\.displayName), festival: festival.name,
            dates: FestivalDates.text(from: festival.startDate, to: festival.endDate),
            accept: { answer(card, true) }, decline: { answer(card, false) })
    }

    private func artistRow(_ artist: Artist) -> some View {
        HStack {
            Text(artist.name).efText(.body).foregroundStyle(EFTextColor.ink.color)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").foregroundStyle(EFTextColor.muted.color).accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title)
            content()
        }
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
