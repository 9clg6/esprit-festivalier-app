import EFDesign
import EFDomain
import SwiftUI

/// E1: à la une, programmations, ce week-end (or ce mois-ci), derniers articles. Empty sections are hidden.
struct HomeView: View {
    @Environment(FavoritesModel.self) private var favorites
    @Environment(AccountModel.self) private var account
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var path: [Route] = Self.initialPath
    @State private var contestHero = ContestHeroModel()
    let environment: AppEnvironment
    /// "Tout voir" of the weekend section: the Festivals tab on that period.
    let showFestivals: (FestivalFilter.Period) -> Void
    let showArticles: () -> Void

    /// Debug builds only: `-openLineups YES`, `-openLineup <festival id>`, `-openArtist <id>`, `-openContest <id>`
    /// (simulator runs).
    private static var initialPath: [Route] {
        #if DEBUG
        let defaults = UserDefaults.standard
        if let id = defaults.string(forKey: "openContest") { return [.contest(id)] }
        if let id = defaults.string(forKey: "openArtist") { return [.lineups, .artist(id)] }
        if let id = defaults.string(forKey: "openLineup") { return [.lineups, .festivalLineup(id)] }
        return defaults.bool(forKey: "openLineups") ? [.lineups] : []
        #else
        []
        #endif
    }

    var body: some View {
        NavigationStack(path: $path) {
            Loaded(reloadsOnActive: true) {
                let data = try await environment.lineupData()
                // Articles come from the site: offline, the other sections still show.
                let articles = (try? await environment.articles.articles(category: nil)) ?? []
                return HomeFeed.compose(
                    festivals: data.festivals, lineups: data.lineups, artists: data.artists, articles: articles,
                    now: Date(), calendar: AppEnvironment.calendar
                )
            } content: { feed, reload in
                ScrollView {
                    VStack(alignment: .leading, spacing: 32) { sections(feed) }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                }
                .refreshable { await reload() }
            }
            // The logo is the header; "Accueil" stays the back button label of pushed screens.
            .navigationTitle("Accueil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    // Light letters with a dark outline: readable in light and dark mode as is.
                    Image("Logo")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 32)
                        .accessibilityLabel("Esprit Festivalier")
                        .accessibilityAddTraits(.isHeader)
                }
            }
            .profileButton(environment)
            .routes(environment)
        }
        .environment(\.pushRoute) { path.append($0) }
        // Again when back from a pushed screen (« Tu participes ») and when the account changes.
        .task(id: "\(path.isEmpty)\(account.session?.userId ?? "")") {
            await contestHero.reload(environment, accountId: account.session?.userId)
        }
    }

    @ViewBuilder private func sections(_ feed: HomeFeed) -> some View {
        ContestHero(model: contestHero)
        if let article = feed.featured {
            NavigationLink(value: Route.article(article)) {
                HeroCard(
                    imageURL: article.imageURL, category: article.category.rawValue, title: article.title,
                    isSponsored: article.isSponsored
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home.featured")
        }
        lineupsSection(feed.latestLineups)
        if !feed.weekend.isEmpty {
            section {
                SectionHeader(feed.weekendPeriod == .thisWeekend ? "Ce week-end" : "Ce mois-ci") {
                    showFestivals(feed.weekendPeriod)
                }
            } content: {
                ForEach(feed.weekend) { festival in
                    NavigationLink(value: Route.festival(festival.id)) { FestivalRow(festival, favorites: favorites) }
                        .buttonStyle(.plain)
                }
            }
        }
        articlesSection(feed.latestArticles)
    }

    @ViewBuilder private func lineupsSection(_ cards: [LineupAnnouncement]) -> some View {
        if !cards.isEmpty {
            section {
                SectionHeader("Programmations", seeAllValue: Route.lineups)
                if environment.isDemo { DemoCaption() }
            } content: {
                carousel(cards) { card in
                    NavigationLink(value: Route.festivalLineup(card.festival.id)) {
                        FestivalCard(
                            imageURL: card.festival.imageURL, name: card.festival.name,
                            when: card.festival.whenText,
                            artistCount: card.artistNames.count + card.remainingCount
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder private func articlesSection(_ articles: [Article]) -> some View {
        if !articles.isEmpty {
            section {
                SectionHeader("Derniers articles", seeAll: showArticles)
            } content: {
                carousel(articles) { article in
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

    private func section<Header: View, Content: View>(
        @ViewBuilder header: () -> Header, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            header()
            content()
        }
    }

    /// Horizontal cards; a vertical list at accessibility text sizes.
    @ViewBuilder private func carousel<Item: Identifiable, Card: View>(
        _ items: [Item], @ViewBuilder card: @escaping (Item) -> Card
    ) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 12) { ForEach(items, content: card) }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(items) { card($0).frame(width: 260) }
                }
            }
            .scrollClipDisabled()
        }
    }
}
