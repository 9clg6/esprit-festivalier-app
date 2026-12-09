import EFData
import EFDesign
import EFDomain
import SwiftUI

/// E10: the site's articles, filtered by section.
struct ArticlesView: View {
    @State private var model: ArticlesModel
    @State private var path: [Route] = []
    /// Set by a tapped article notification.
    @Binding private var opened: Article?
    /// Set by a section link in an article.
    @Binding private var requestedCategory: Article.Category?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let environment: AppEnvironment

    init(environment: AppEnvironment, opened: Binding<Article?>, requestedCategory: Binding<Article.Category?>) {
        self.environment = environment
        _model = State(initialValue: ArticlesModel(
            source: environment.articles, lists: environment.articleLists, feed: environment.articleFeed))
        _opened = opened
        _requestedCategory = requestedCategory
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                if let cachedAt = model.offlineSince { OfflineBanner(cachedAt: cachedAt) }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        chips
                        content
                    }
                    .padding(.horizontal, 16)
                }
                .refreshable { await model.load() }
            }
            .background(EFColorToken.bg.color)
            .navigationTitle("Articles")
            .navigationBarTitleDisplayMode(.large)
            // E11, and a festival opened from an article with the routes of E5.
            .routes(environment)
            .profileButton(environment)
        }
        .environment(\.pushRoute) { path.append($0) }
        .onChange(of: opened, initial: true) {
            guard let opened else { return }
            path = [.article(opened)]
            self.opened = nil
        }
        .onChange(of: requestedCategory, initial: true) {
            guard let category = requestedCategory else { return }
            model.category = category
            path = []
            requestedCategory = nil
        }
        .task {
            await model.load()
            #if DEBUG
            // `-openArticle <index>` opens an article at launch (simulator runs).
            if UserDefaults.standard.object(forKey: "openArticle") != nil,
               model.shown.indices.contains(UserDefaults.standard.integer(forKey: "openArticle")) {
                path = [.article(model.shown[UserDefaults.standard.integer(forKey: "openArticle")])]
            }
            // `-openAuthor <slug>` opens an author page at launch.
            if let slug = UserDefaults.standard.string(forKey: "openAuthor") {
                path = [.author(environment.knownAuthors.ref(slug: slug))]
            }
            #endif
        }
    }

    private var chips: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ArticlesModel.chips, id: \.label) { chip in
                        GenreChip(chip.label, isSelected: model.category == chip.category) {
                            model.category = chip.category
                        }
                        .id(chip.label)
                    }
                }
            }
            .scrollClipDisabled()
            // Keep the selected chip visible, also when a section link sets it.
            .onChange(of: model.category, initial: true) {
                let selected = ArticlesModel.chips.first { $0.category == model.category }
                guard let label = selected?.label else { return }
                withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(label, anchor: .center) }
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .loading:
            ForEach(0..<3, id: \.self) { _ in SkeletonBlock(cornerRadius: 16).frame(height: 280) }
        case .failed:
            EmptyState(
                systemImage: "wifi.exclamationmark", title: "Impossible de charger les articles",
                message: "Vérifie ta connexion, puis réessaie.", actionTitle: "Réessayer"
            ) { Task { await model.load() } }
        case .loaded:
            if let archive = model.archive {
                // A feed article opens with what the feed already holds; an archive card with its stub.
                ArticleCardList(model: archive) {
                    archive.feedArticle($0.key).map(Route.article) ?? .article(.stub($0))
                }
            } else if model.shown.isEmpty {
                EmptyState(
                    systemImage: "newspaper", title: "Pas encore d'article dans cette rubrique",
                    message: "Reviens bientôt, ou regarde les autres rubriques.",
                    actionTitle: "Voir tous les articles"
                ) { model.category = nil }
            } else {
                ForEach(model.shown) { article in
                    NavigationLink(value: Route.article(article)) {
                        SiteArticleCard(
                            imageURL: article.imageURL, category: article.category.rawValue, title: article.title,
                            author: article.author, date: article.publishedAt, isSponsored: article.isSponsored
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
