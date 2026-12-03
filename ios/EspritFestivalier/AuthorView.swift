import EFData
import EFDesign
import EFDomain
import Observation
import SwiftUI

/// The authors the app has met, for the whole app and in memory only: bylines, author blocks and cards.
@MainActor @Observable
final class KnownAuthorsStore {
    private(set) var authors = KnownAuthors()

    func learn(_ author: AuthorRef) { authors.learn(author) }

    func learn(_ summaries: [ArticleSummary]) {
        for summary in summaries {
            if let slug = summary.authorSlug, let name = summary.author { authors.learn(slug: slug, name: name) }
        }
    }

    /// The author of a link `/author/<slug>/`: the name only when it was met, never an invented one.
    func ref(slug: String) -> AuthorRef {
        AuthorRef(slug: slug, name: authors.name(forSlug: slug) ?? "Auteur", avatarURL: nil, bio: nil)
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
                        Text("\(url.host() ?? url.absoluteString) ↗\u{FE0E}").efText(.strongLabel)
                            .foregroundStyle(EFTextColor.accentDark.color).frame(minHeight: 44)
                    }
                    .accessibilityLabel("\(url.host() ?? url.absoluteString), site externe")
                }
            }
        }
        .padding(.top, 8)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var list: some View {
        switch model.state {
        case .loading:
            ForEach(0..<3, id: \.self) { _ in SkeletonBlock(cornerRadius: 16).frame(height: 280) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Chargement")
        case .failed:
            EmptyState(
                systemImage: "wifi.exclamationmark", title: "Impossible de charger les articles",
                message: "Vérifie ta connexion, puis réessaie.", actionTitle: "Réessayer"
            ) { Task { await model.retry() } }
        case .loaded:
            if model.articles.isEmpty {
                EmptyState(
                    systemImage: "newspaper", title: "Pas encore d'article",
                    message: "Reviens bientôt.")
            } else {
                ForEach(model.articles, id: \.key) { summary in
                    NavigationLink(value: Route.article(.stub(summary))) {
                        ArticleCard(
                            imageURL: summary.imageURL, category: summary.category?.rawValue ?? "",
                            title: summary.title, author: summary.author ?? "",
                            date: summary.publishedAt ?? Article.stubDate)
                    }
                    .buttonStyle(.plain)
                }
                more
            }
        }
    }

    /// The next page, asked when the bottom of the list comes into view.
    @ViewBuilder private var more: some View {
        if model.moreFailure != nil {
            VStack(spacing: 12) {
                Text("Impossible de charger la suite").efText(.strongLabel).foregroundStyle(EFTextColor.ink.color)
                SecondaryButton("Réessayer") { Task { await model.retry() } }
            }
            .padding(.vertical, 8)
        } else if model.hasMore {
            SkeletonBlock(cornerRadius: 16).frame(height: 280)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Chargement de la suite")
                .task(id: model.articles.count) { await model.loadMore() }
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
