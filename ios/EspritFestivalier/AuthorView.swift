import EFData
import EFDesign
import EFDomain
import Observation
import SwiftUI

/// The authors the app has met, for the whole app and in memory only: bylines, author blocks and cards.
@MainActor @Observable
final class KnownAuthorsStore {
    private(set) var authors = KnownAuthors()
    /// What was met of each author, by slug: a photo or a presentation seen once is kept.
    private var refs: [String: AuthorRef] = [:]

    /// A poorer ref (a name only) never overwrites a richer one: the missing parts stay.
    func learn(_ author: AuthorRef) {
        let old = refs[author.slug]
        refs[author.slug] = AuthorRef(
            slug: author.slug, name: author.name, avatarURL: author.avatarURL ?? old?.avatarURL,
            bio: author.bio ?? old?.bio)
        authors.learn(author)
    }

    func learn(_ summaries: [ArticleSummary]) {
        for summary in summaries {
            if let slug = summary.authorSlug, let name = summary.author {
                learn(AuthorRef(slug: slug, name: name, avatarURL: nil, bio: nil))
            }
        }
    }

    /// The author of a link or a credit: what was met, else the slug with the name « Auteur » (never an
    /// invented name).
    func ref(slug: String) -> AuthorRef {
        refs[slug] ?? AuthorRef(slug: slug, name: "Auteur", avatarURL: nil, bio: nil)
    }
}

/// Photo, else the initials of `ArtistAvatar`. Decorative: the name is next to it.
struct AuthorAvatar: View {
    let author: AuthorRef
    let size: CGFloat

    var body: some View {
        ArtistAvatar(name: author.name, size: size)
            .overlay {
                if let url = author.avatarURL {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image { image.resizable().scaledToFill() }
                    }
                    .clipShape(Circle())
                }
            }
            .accessibilityHidden(true)
    }
}

/// E16: the author's head at once, then their articles one page at a time (FR-029).
struct AuthorView: View {
    @State private var model: AuthorPageModel
    @State private var safariURL: SafariItem?
    private let authors: KnownAuthorsStore
    private let slug: String

    init(author: AuthorRef, source: any AuthorSource, authors: KnownAuthorsStore) {
        self.authors = authors
        slug = author.slug
        _model = State(initialValue: AuthorPageModel(author: author, source: source))
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                header
                list
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .background(EFColorToken.bg.color)
        .navigationTitle("Auteur")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: model.siteURL) { Label("Partager", systemImage: "square.and.arrow.up") }
            }
        }
        .sheet(item: $safariURL) { SafariView(url: $0.url).ignoresSafeArea() }
        .environment(\.openURL, OpenURLAction { safariURL = SafariItem(url: $0); return .handled })
        .task { await model.load() }
        .onChange(of: model.articles) { authors.learn(model.articles) }
        .onChange(of: model.state) { if model.state == .loaded { authors.learn(author) } }
    }

    private var author: AuthorRef {
        AuthorRef(slug: slug, name: model.name, avatarURL: model.avatarURL, bio: model.bio)
    }

    private var header: some View {
        VStack(spacing: 8) {
            AuthorAvatar(author: author, size: 80)
            Text(model.name).efText(.title1).foregroundStyle(EFTextColor.ink.color)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            if let bio = model.bio {
                Text(bio).efText(.body).foregroundStyle(EFTextColor.ink2.color).multilineTextAlignment(.center)
            }
            if let count = model.articleCount {
                Text(count == 1 ? "1 article" : "\(count) articles")
                    .efText(.bodySecondary).foregroundStyle(EFTextColor.muted.color)
            }
            FlowLayout(spacing: 8) {
                ForEach(model.links, id: \.self) { url in
                    Button { safariURL = SafariItem(url: url) } label: {
                        Text("\(Self.linkName(url)) ↗\u{FE0E}").efText(.strongLabel)
                            .foregroundStyle(EFTextColor.accentDark.color).frame(minHeight: 44)
                    }
                    .accessibilityLabel("\(Self.linkName(url)), site externe")
                }
            }
        }
        .padding(.top, 8)
        .accessibilityElement(children: .contain)
    }

    private static let networks = [
        "instagram.com": "Instagram", "facebook.com": "Facebook", "x.com": "X", "twitter.com": "X",
        "youtube.com": "YouTube", "tiktok.com": "TikTok", "linkedin.com": "LinkedIn", "bsky.app": "Bluesky",
        "soundcloud.com": "SoundCloud", "spotify.com": "Spotify"
    ]

    /// « Instagram » for a known network, else the host without « www. ».
    static func linkName(_ url: URL) -> String {
        let host = String((url.host() ?? url.absoluteString).lowercased().trimmingPrefix("www."))
        return networks.first { host == $0.key || host.hasSuffix("." + $0.key) }?.value ?? host
    }

    @ViewBuilder private var list: some View {
        switch model.state {
        case .loading:
            ForEach(0..<3, id: \.self) { _ in SkeletonBlock(cornerRadius: 16).frame(height: 280) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Chargement")
        case .failed(let failure):
            EmptyState(
                systemImage: "wifi.exclamationmark",
                title: failure == .offline ? "Articles indisponibles hors ligne" : "Impossible d'afficher les articles",
                message: failure == .offline ? "Vérifie ta connexion, puis réessaie." : "Réessaie dans un instant.",
                actionTitle: "Réessayer"
            ) { Task { await model.retry() } }
        case .loaded:
            if model.articles.isEmpty {
                EmptyState(
                    systemImage: "newspaper", title: "Pas encore d'article",
                    message: "Reviens bientôt.")
            } else {
                ForEach(model.articles, id: \.key) { summary in
                    NavigationLink(value: Route.article(.stub(summary))) {
                        SiteArticleCard(
                            imageURL: summary.imageURL, category: summary.category?.rawValue ?? "",
                            title: summary.title, author: summary.author ?? "", date: summary.publishedAt,
                            isSponsored: summary.isSponsored == true)
                    }
                    .buttonStyle(.plain)
                }
                more
            }
        }
    }

    /// The next page is asked when the skeleton appears, and again after each page read while it is still
    /// there (also after a page of duplicates). A request may start early; it is cancelled when the skeleton
    /// leaves the screen. While « Réessayer » runs, the skeleton replaces the button.
    /// Do not put `.id(model.nextPageNumber)` back on this skeleton: in the LazyVStack its `.task` never
    /// started (measured on the simulator, page 2 never loaded).
    @ViewBuilder private var more: some View {
        if let failure = model.moreFailure, !model.isLoadingMore {
            VStack(spacing: 12) {
                Text(failure == .offline ? "Suite indisponible hors ligne" : "Impossible de charger la suite")
                    .efText(.strongLabel).foregroundStyle(EFTextColor.ink.color)
                SecondaryButton("Réessayer") { Task { await model.retry() } }
            }
            .padding(.vertical, 8)
        } else if model.hasMore || model.moreFailure != nil {
            SkeletonBlock(cornerRadius: 16).frame(height: 280)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Chargement de la suite")
                .task(id: model.nextPageNumber) { await model.loadMore() }
        }
    }
}

/// End of E11: the author's card, « Voir ses articles » opens E16.
struct AuthorBlock: View {
    let author: AuthorRef
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                AuthorAvatar(author: author, size: 48)
                VStack(alignment: .leading, spacing: 4) {
                    Text(author.name).efText(.strongLabel).foregroundStyle(EFTextColor.ink.color)
                    if let bio = author.bio {
                        Text(bio).efText(.bodySecondary).foregroundStyle(EFTextColor.ink2.color)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            SecondaryButton("Voir ses articles", action: open)
                .accessibilityHint("Articles de \(author.name)")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EFColorToken.card.color, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

#Preview("Light") { AuthorPreview() }
#Preview("Dark") { AuthorPreview().preferredColorScheme(.dark) }
#Preview("AX3") { AuthorPreview().dynamicTypeSize(.accessibility3) }

private struct AuthorPreview: View {
    var body: some View {
        NavigationStack {
            AuthorView(
                author: AuthorRef(slug: "sebastien-martinez", name: "Sébastien Martinez", avatarURL: nil, bio: nil),
                source: MockAuthorSource(pageSize: 2), authors: KnownAuthorsStore())
                .routes(AppEnvironment(kind: .mock))
        }
    }
}

#Preview("AuthorBlock AX3") {
    AuthorBlock(
        author: AuthorRef(
            slug: "mano-le-bris", name: "Mano Le Bris", avatarURL: nil, bio: "Reporter bénévole pour Esprit Festivalier"
        ), open: {}
    )
    .padding(16).background(EFColorToken.bg.color).dynamicTypeSize(.accessibility3)
}
