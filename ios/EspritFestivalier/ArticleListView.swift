import EFData
import EFDesign
import EFDomain
import SwiftUI

/// The generic list screen (FR-032): the articles of a festival, an artist, a tag or a category, one page at a time.
/// `title` is the name the link knows; "" shows the page's own title once read.
struct ArticleListView: View {
    @State private var model: ArticleListModel
    private let authors: KnownAuthorsStore
    private let title: String

    init(ref: ArticleListRef, title: String, source: any ArticleListSource, authors: KnownAuthorsStore) {
        self.authors = authors
        self.title = title
        _model = State(initialValue: ArticleListModel(ref: ref, title: title, source: source))
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) { list }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
        }
        .background(EFColorToken.bg.color)
        .navigationTitle(title.isEmpty ? (model.title.isEmpty ? "Articles" : model.title) : title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.load() }
        .onChange(of: model.articles) { authors.learn(model.articles) }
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
                EmptyState(systemImage: "newspaper", title: "Pas encore d'article", message: "Reviens bientôt.")
            } else {
                ForEach(model.articles, id: \.key) { ArticleListCard(summary: $0) }
                more
            }
        }
    }

    /// As the author page: the next page is asked when the skeleton appears (see `AuthorView.more`).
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

/// A card of a list page, opening the article.
struct ArticleListCard: View {
    let summary: ArticleSummary

    var body: some View {
        NavigationLink(value: Route.article(.stub(summary))) {
            SiteArticleCard(
                imageURL: summary.imageURL, category: summary.category?.rawValue ?? "", title: summary.title,
                author: summary.author ?? "", date: summary.publishedAt, isSponsored: summary.isSponsored == true)
        }
        .buttonStyle(.plain)
    }
}

/// E5's « Articles » section: the first three cards, « Tout voir » when there is more. Hidden while loading, when
/// the page cannot be read and when it holds no article. The model is loaded by the screen: a task on a section
/// that is empty never runs.
struct FestivalArticlesSection: View {
    let model: ArticleListModel
    let ref: ArticleListRef
    let name: String

    var body: some View {
        if model.state == .loaded, !model.preview.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                if model.hasSeeAll {
                    SectionHeader("Articles", seeAllValue: Route.articleList(ref, title: name))
                } else {
                    SectionHeader("Articles")
                }
                ForEach(model.preview, id: \.key) { ArticleListCard(summary: $0) }
            }
        }
    }
}

#Preview("Light") { ArticleListPreview() }
#Preview("Dark") { ArticleListPreview().preferredColorScheme(.dark) }
#Preview("AX3") { ArticleListPreview().dynamicTypeSize(.accessibility3) }

private struct ArticleListPreview: View {
    var body: some View {
        NavigationStack {
            ArticleListView(
                ref: .tag(slug: "concert"), title: "", source: MockArticleListSource(pageSize: 4),
                authors: KnownAuthorsStore())
                .routes(AppEnvironment(kind: .mock))
        }
    }
}
