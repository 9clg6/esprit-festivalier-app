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

    private var list: some View { ArticleCardList(model: model) }
}

/// What `ArticleCardList` reads: a paged list of articles, an author's or a list page's.
@MainActor protocol PagedArticles: AnyObject {
    var articles: [ArticleSummary] { get }
    /// The first page is being asked for.
    var isLoading: Bool { get }
    var failure: ArticleReaderModel.Failure? { get }
    var hasMore: Bool { get }
    var moreFailure: ArticleReaderModel.Failure? { get }
    var isLoadingMore: Bool { get }
    var nextPageNumber: Int { get }
    func retry() async
    func loadMore() async
}

extension AuthorPageModel: PagedArticles {
    var isLoading: Bool { state == .loading }
    var failure: Failure? { if case .failed(let failure) = state { failure } else { nil } }
}

extension ArticleListModel: PagedArticles {
    var isLoading: Bool { state == .loading }
    var failure: Failure? { if case .failed(let failure) = state { failure } else { nil } }
}

extension CategoryArchiveModel: PagedArticles {
    var isLoading: Bool { false }
    var failure: Failure? { nil }
}

/// The cards of a paged list (E16 and the generic list screen): skeletons, « Réessayer », the empty state, then
/// one card per article and the next page.
struct ArticleCardList<Model: PagedArticles>: View {
    let model: Model
    /// Where a card leads; the stub of the card unless the screen holds more of the article.
    var route: (ArticleSummary) -> Route = { .article(.stub($0)) }

    var body: some View {
        if model.isLoading {
            ForEach(0..<3, id: \.self) { _ in SkeletonBlock(cornerRadius: 16).frame(height: 280) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Chargement")
        } else if let failure = model.failure {
            EmptyState(
                systemImage: "wifi.exclamationmark",
                title: failure == .offline ? "Articles indisponibles hors ligne" : "Impossible d'afficher les articles",
                message: failure == .offline ? "Vérifie ta connexion, puis réessaie." : "Réessaie dans un instant.",
                actionTitle: "Réessayer"
            ) { Task { await model.retry() } }
        } else if model.articles.isEmpty, !model.hasMore {
            EmptyState(systemImage: "newspaper", title: "Pas encore d'article", message: "Reviens bientôt.")
        } else {
            ForEach(model.articles, id: \.key) { ArticleListCard(summary: $0, route: route($0)) }
            more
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

/// A card of a list page, opening the article.
struct ArticleListCard: View {
    let summary: ArticleSummary
    var route: Route?

    var body: some View {
        NavigationLink(value: route ?? Route.article(.stub(summary))) {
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
