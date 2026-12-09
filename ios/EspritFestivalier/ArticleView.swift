import EFData
import EFDesign
import EFDomain
import SwiftUI

/// E11: the feed's cover, title and excerpt at once, then the full text rendered natively (ADR-007).
/// `model.fullTextDisplayed` is the signal read counting listens to (FR-036).
struct ArticleView: View {
    @State private var model: ArticleReaderModel
    @State private var safariURL: SafariItem?
    @State private var zoomed: ZoomItem?
    /// The festival or artist link being resolved: a new link cancels it, the same link tapped again waits for it.
    @State private var lookup: (url: URL, task: Task<Void, Never>)?
    /// The screen's width, measured: images ask the site the size they are shown at (0 until measured).
    @State private var screenWidth: CGFloat = 0
    /// Set once the full text was counted: a read counts once per screen.
    @State private var counted = false
    /// The known author each photo caption names, computed once when the text loads (never in `body`).
    @State private var captionAuthors: [String: AuthorRef] = [:]
    /// The parent's action: Mail and Phone for `mailto:` and `tel:`.
    @Environment(\.openURL) private var openURL
    @Environment(\.pushRoute) private var push
    @Environment(\.showCategory) private var showCategory
    @Environment(\.displayScale) private var displayScale
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let environment: AppEnvironment
    /// Reactions and reads are kept under it (ADR-007); nil (no number in the address): neither.
    private let key: ArticleKey?

    init(article: Article, environment: AppEnvironment) {
        self.environment = environment
        key = ArticleKey(numbered: article.link)
        _model = State(initialValue: ArticleReaderModel(article: article, source: environment.articleContent))
    }

    var body: some View {
        ScrollView {
            // Lazy: a long article builds only the blocks on screen.
            LazyVStack(alignment: .leading, spacing: 16) {
                if let heroURL { hero(heroURL) }
                header.padding(.horizontal, 16)
                text
                // Keep these three as ONE child. As separate children of the LazyVStack the reader hung at 100 % CPU
                // at accessibility sizes (simulator: 3/3 hangs; 8/8 passes with one VStack). Why, inside SwiftUI,
                // is unknown: do not split them again.
                VStack(alignment: .leading, spacing: 16) {
                    // E11: under the text (its inline « Lire aussi » cards included), before tags and author.
                    if let key {
                        ReactionBar(article: key, service: environment.reactions)
                            .padding(.horizontal, 16)
                            .padding(.top, 8)
                    }
                    if let author = content?.author {
                        AuthorBlock(author: author) { push(.author(author)) }.padding(.horizontal, 16)
                    }
                    ShareLink(item: article.link) {
                        Label("Partager", systemImage: "square.and.arrow.up")
                            .efText(.strongLabel)
                            .foregroundStyle(EFTextColor.accentDark.color)
                            .frame(maxWidth: .infinity, minHeight: 50)
                    }
                    .padding(.horizontal, 16)
                }
            }
            .padding(.bottom, 24)
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { screenWidth = $0 }
        // Without a photo the article starts below the bar.
        .ignoresSafeArea(edges: heroURL == nil ? [] : .top)
        .background(EFColorToken.bg.color)
        .navigationBarTitleDisplayMode(.inline)
        .environment(\.openURL, OpenURLAction { url in
            open(url)
            return .handled
        })
        .sheet(item: $safariURL) { SafariView(url: $0.url).ignoresSafeArea() }
        .fullScreenCover(item: $zoomed) { ZoomedImage(image: $0.image) }
        .task {
            if case .loading = model.state { await model.load() }
        }
        .onChange(of: content, initial: true) { learnAuthors() }
        .task(id: model.fullTextDisplayed) {
            // Anonymous: the article and the Paris day only (FR-036), once per day on this device.
            // Only the full text counts: never the excerpt, never a failure.
            // swiftlint:disable:next todo
            // TODO(STORY-030): skip when the audience-measurement setting is off; counted by default until it exists.
            guard model.fullTextDisplayed, !counted, let key else { return }
            counted = true
            try? await environment.reads.articleShown(key, fullText: true, at: .now)
        }
        .onDisappear {
            lookup?.task.cancel()
            lookup = nil
        }
    }

    private var article: Article { model.article }

    private var content: ArticleContent? {
        if case .loaded(let content) = model.state { content } else { nil }
    }

    /// The cover once loaded, the feed's photo before: both asked at the same size, so the same photo keeps
    /// the same address and does not reload.
    private var heroURL: URL? { content?.cover?.url ?? article.imageURL }

    /// The reading column: edge to edge on iPhone, 680 pt beyond.
    private var columnWidth: CGFloat { min(screenWidth, 680) }

    private func hero(_ url: URL) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // Full bleed under the status bar and the navigation bar, like E5.
            Button {
                if let cover = content?.cover { zoom(cover) }
            } label: {
                EFColorToken.thumb.color
                    .frame(height: 320)
                    .overlay {
                        if screenWidth > 0 {
                            // ponytail: fill 320 pt high assumes a 3:2 photo at most; wider ones are slightly soft.
                            AsyncImage(url: SiteImage.url(
                                url, pointWidth: Double(max(columnWidth, 480)), scale: Double(displayScale)
                            )) { phase in
                                if let image = phase.image { image.resizable().scaledToFill() }
                            }
                        }
                    }
                    .overlay { HeroScrim() }
                    .clipped()
            }
            .buttonStyle(.plain)
            .accessibilityHidden(content?.cover == nil)
            .accessibilityLabel(coverLabel)
            .accessibilityAddTraits(.isImage)
            if let caption = content?.cover?.caption {
                ImageCaption(text: caption, author: coverCaptionAuthor) { push(.author($0)) }
                    .padding(.horizontal, 16)
            }
        }
    }

    // MARK: Header: VoiceOver reads the title, then the meta, then the text.

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            meta
            let title = content?.title ?? article.title
            if title.isEmpty {
                // An article known only by its address: a skeleton while it loads, nothing after a failure.
                if case .loading = model.state { SkeletonBlock(cornerRadius: 8).frame(height: 64) }
            } else {
                Text(title).efText(.title1).foregroundStyle(EFTextColor.ink.color)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilitySortPriority(3)
            }
            if let chapo = content?.chapo {
                Text(chapo).efText(.body).foregroundStyle(EFTextColor.ink.color).accessibilitySortPriority(1)
            }
            signature
        }
        .accessibilityElement(children: .contain)
    }

    private var meta: some View {
        // Accessibility sizes: one item per line rather than a clipped row.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            let category = (content?.category ?? article.category).rawValue
            if !category.isEmpty {
                Text(category).efText(.sectionHeader).foregroundStyle(EFTextColor.accentDark.color)
            }
            if let festival = content?.festival,
               let url = URL(string: "https://\(SiteLink.siteHost)/festival/\(festival.slug)/") {
                Button("· \(festival.name) ↗\u{FE0E}") { open(url) }
                    .efText(.sectionHeader)
                    .foregroundStyle(EFTextColor.accentDark.color)
                    .frame(minHeight: 44)
            }
            if content?.isSponsored ?? article.isSponsored { Badge("Sponsorisé") }
        }
        .accessibilitySortPriority(2)
    }

    /// "Mano Le Bris · 25 nov. 2026 · 3 min"; nil for an article known only by its address, until it loads.
    private func byline(includingAuthor: Bool) -> String? {
        guard content != nil || article.publishedAt != Article.stubDate else { return nil }
        let day = (content?.publishedAt ?? article.publishedAt).formatted(
            .dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "fr_FR")))
        let author = includingAuthor ? content?.author?.name ?? article.author : ""
        let minutes = content?.readingMinutes.map { "\($0) min" }
        return ([author, day] + [minutes].compactMap { $0 }).filter { !$0.isEmpty }.joined(separator: " · ")
    }

    // MARK: Text

    @ViewBuilder private var text: some View {
        switch model.state {
        case .loading:
            excerpt
            VStack(spacing: 12) {
                ForEach(0..<3, id: \.self) { _ in SkeletonBlock(cornerRadius: 8).frame(height: 72) }
            }
            .padding(.horizontal, 16)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Chargement du texte")
        case .loaded:
            ForEach(model.rendered) { block in
                ArticleBlockView(
                    block: block.kind, imageURL: imageURL, roundsImages: screenWidth > 680, zoom: zoom,
                    // Third-party content loads only on tap, in a Safari sheet (NFR-005).
                    play: { open($0.url) }, read: { open($0.url, title: $0.title) },
                    captionAuthors: captionAuthors, openAuthor: { push(.author($0)) })
            }
            .tint(EFTextColor.accentDark.color)
        case .failed(let failure):
            excerpt
            failed(failure)
        }
    }

    @ViewBuilder private var excerpt: some View {
        let paragraphs = article.body.isEmpty ? [article.excerpt].filter { !$0.isEmpty } : article.body
        ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
            // 17 pt, line height about 1.5.
            Text(paragraph).efText(.body).lineSpacing(8).foregroundStyle(EFTextColor.ink.color)
                .padding(.horizontal, 16)
        }
    }

    /// Never a silent Safari: the site is a choice, offered only when the page cannot be read (ADR-007).
    private func failed(_ failure: ArticleReaderModel.Failure) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(failure == .offline ? "Article complet indisponible hors ligne"
                                     : "Impossible d'afficher cet article dans l'app")
                .efText(.strongLabel)
                .foregroundStyle(EFTextColor.ink.color)
            SecondaryButton("Réessayer") { Task { await model.retry() } }
            if model.showsOpenOnSite {
                Button("Ouvrir sur le site ↗\u{FE0E}") { safariURL = SafariItem(url: article.link) }
                    .efText(.strongLabel)
                    .foregroundStyle(EFTextColor.accentDark.color)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    // MARK: Actions

    private func zoom(_ image: ArticleImage) {
        // Reduce Motion: no slide-up, the picture fades in.
        var transaction = Transaction()
        transaction.disablesAnimations = reduceMotion
        withTransaction(transaction) { zoomed = ZoomItem(image: image) }
        // A link still resolving must not push a screen or open Safari under the photo.
        lookup?.task.cancel()
        lookup = nil
    }

    /// A body photo at the column's width; nil until the width is measured (never a wasted small load).
    private func imageURL(_ image: ArticleImage) -> URL? {
        guard screenWidth > 0 else { return nil }
        return SiteImage.url(image.url, pointWidth: Double(columnWidth), scale: Double(displayScale))
    }

    /// `title`: the link's text (« Lire aussi »), shown while the article loads.
    private func open(_ url: URL, title: String = "") {
        if lookup?.url == url { return }
        lookup?.task.cancel()
        lookup = nil
        switch model.destination(for: url) {
        case .article(let address): push(.article(.stub(address, title: title)))
        case .festival(let slug):
            resolve(url, otherwise: .festival(slug: slug)) {
                let festivals = (try? await environment.festivals.festivals(updatedSince: nil)) ?? []
                return festivals.first { $0.matches(siteSlug: slug) }.map { .festival($0.id) }
            }
        case .artist(let slug):
            resolve(url, otherwise: .artist(slug: slug)) {
                let artists = (try? await environment.lineupData().artists) ?? []
                return artists.first { $0.matches(siteSlug: slug) }.map { .artist($0.id) }
            }
        case .category(let slug): openCategory(slug)
        case .author(let slug): push(.author(environment.knownAuthors.ref(slug: slug)))
        case .tag(let slug): push(.articleList(.tag(slug: slug), title: ""))
        case .external(let address): safariURL = SafariItem(url: address)
        case .system(let address): openURL(address)
        case .ignored: break
        }
    }

    private func openCategory(_ slug: String) {
        if let category = Article.Category(siteSlug: slug) {
            showCategory(category)
        } else {
            push(.articleList(.category(slug: slug), title: ""))
        }
    }

    /// The screen of `route()` when the catalogue knows it, otherwise the list of the link's page on the site.
    private func resolve(_ url: URL, otherwise list: ArticleListRef, route: @escaping @MainActor () async -> Route?) {
        lookup = (url, Task {
            let found = await route()
            // Left the screen or opened another link meanwhile.
            guard !Task.isCancelled else { return }
            lookup = nil
            if let found { push(found) } else { push(.articleList(list, title: "")) }
        })
    }
}

extension ArticleView {
    /// The author, once the page is read: avatar and name, a link to E16 (UX E11).
    @ViewBuilder var signature: some View {
        if let author = content?.author {
            HStack(alignment: .top, spacing: 12) {
                AuthorAvatar(author: author, size: 32).frame(height: 44)
                VStack(alignment: .leading, spacing: 0) {
                    Button { push(.author(author)) } label: {
                        Text("Par \(author.name)").efText(.bodySecondary).underline()
                            .multilineTextAlignment(.leading)
                            .foregroundStyle(EFTextColor.accentDark.color)
                            .frame(minHeight: 44, alignment: .leading)
                    }
                    .accessibilityHint("Voir ses articles")
                    if let line = byline(includingAuthor: false) {
                        Text(line).efText(.bodySecondary).foregroundStyle(EFTextColor.muted.color)
                    }
                }
            }
            .accessibilitySortPriority(2)
        } else if let line = byline(includingAuthor: true) {
            Text(line).efText(.bodySecondary).foregroundStyle(EFTextColor.muted.color)
                .accessibilitySortPriority(2)
        }
    }

    /// The cover's label: its caption, or its alt when the caption is a link of its own.
    var coverLabel: String {
        guard let cover = content?.cover else { return "Photo" }
        return (coverCaptionAuthor == nil ? cover.caption ?? cover.alt : cover.alt) ?? "Photo"
    }

    var coverCaptionAuthor: AuthorRef? { content?.cover?.caption.flatMap { captionAuthors[$0] } }

    /// Feeds the app's known authors with what this article shows, then finds who its photo captions name.
    func learnAuthors() {
        guard let content else { return }
        let known = environment.knownAuthors
        if let author = content.author { known.learn(author) }
        known.learn(content.related)
        known.learn(content.blocks.compactMap { if case .readAlso(let summary) = $0 { summary } else { nil } })
        let captions = ([content.cover] + content.blocks.map { if case .image(let image) = $0 { image } else { nil } })
            .compactMap { $0?.caption }
        captionAuthors = captions.reduce(into: [:]) { result, caption in
            if let slug = known.authors.slug(inCaption: caption) { result[caption] = known.ref(slug: slug) }
        }
    }
}

private struct ZoomItem: Identifiable {
    let image: ArticleImage
    var id: URL { image.url }
}

extension Article {
    /// The date of an article known only by its address: the reader fills in the rest.
    static let stubDate = Date.distantPast

    /// An article of an author's list: its title, photo and date are known before its text.
    static func stub(_ summary: ArticleSummary) -> Article {
        Article(
            id: summary.key.rawValue, title: summary.title, link: summary.url,
            category: summary.category ?? Category(rawValue: ""), author: summary.author ?? "",
            publishedAt: summary.publishedAt ?? stubDate, imageURL: summary.imageURL,
            isSponsored: summary.isSponsored == true)
    }

    /// An article known only by its address (a link in another article).
    static func stub(_ url: URL, title: String = "") -> Article {
        Article(
            id: ArticleKey(url: url).rawValue, title: title, link: url, category: Category(rawValue: ""),
            author: "", publishedAt: stubDate, imageURL: nil)
    }
}
