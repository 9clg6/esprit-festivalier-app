import EFData
import EFDomain
import Foundation

/// The sources the screens depend on, chosen by the `EF_DATA_SOURCE` Info.plist value.
struct AppEnvironment: Sendable {
    let festivals: any FestivalSource
    let lineups: any LineupSource
    let articles: any ArticleSource
    let articleFeed: SiteFeed
    /// The full text of an article (E11), with a copy on the device (ADR-007).
    let articleContent: any ArticleContentSource
    /// The authors' pages (E16): the site's, as the articles are.
    let authorPages: any AuthorSource
    /// The list pages of the site (festival, artist, tag, category): the generic list screen and E5's section.
    let articleLists: any ArticleListSource = AppEnvironment.articleListSource()
    /// The authors met in bylines, author blocks and cards, for the caption links.
    let knownAuthors: KnownAuthorsStore
    let artists: any ArtistSource
    /// Favorites, kept in Application Support (not Caches: the system may empty Caches).
    let favorites: FavoritesModel
    /// Picked sets of the timetables.
    let picks: PicksModel
    /// Every local notification: reminders, new articles, Profil switches.
    let notifications: NotificationsModel
    /// Nil unless the data is real: mock, demo and UI tests never register for push.
    let deviceRegistrar: HTTPDeviceRegistrar?
    /// Favorite sheets and images kept on the device (STORY-008).
    let offline: OfflineCache
    /// My reactions on articles, on the device until the server (STORY-058, STORY-061).
    let reactions: LocalReactionService
    /// Anonymous audience events and their consent switch (STORY-030).
    let audience: AudienceMeter
    /// "J'y vais" and the favorite rule (STORY-071), on the device until the server.
    let social: SocialModel
    /// The service behind `social`, for the friends screens (STORY-072).
    let socialService: any SocialService
    /// E18, which E12 also reads for the requests waiting (STORY-072).
    let friends: FriendsModel
    /// The address book, read only by « Retrouver mes contacts » (STORY-073).
    let contacts: any ContactsSource
    /// « On peut me trouver par mon pseudo / numéro », shared by E12 and E19 (STORY-073).
    let findability: FindabilityModel
    /// A friend link that was opened: E20 or the reason there is none (STORY-074).
    let linkOpener: FriendLinkOpener
    /// A festival link that was opened: E5, or the notice that the festival is gone (STORY-085).
    let festivalOpener: FestivalLinkOpener
    /// The invitations I received: the cards of E9 and the banner of E5 (STORY-076).
    let invitations: InvitationsModel
    /// The contests and my participations, on the device (STORY-046).
    let contests: any ContestSource
    let contestStore: ContestStore
    /// The account and the data export (STORY-022, STORY-032).
    let account: AccountModel
    /// Lineups and artists are demo data: the screens say so.
    let isDemo: Bool

    /// Debug builds only: `-fakeContacts granted|denied` stands for the address book (screenshots).
    private static func addressBook() -> any ContactsSource {
        #if DEBUG
        if let fake = UserDefaults.standard.string(forKey: "fakeContacts") {
            return FakeContacts(grants: fake == "granted")
        }
        #endif
        return SystemContacts()
    }

    /// Debug builds only: `-articleListSource mock` serves the demo articles instead of the site's pages (UI tests).
    private static func articleListSource() -> any ArticleListSource {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "articleListSource") == "mock" { return MockArticleListSource() }
        #endif
        return SitePageArticleListSource()
    }

    /// Debug builds only: `-resetDemoState YES` erases the app's whole data folder (social, going, favorites,
    /// picks, reactions, reads, account) and the app's UserDefaults before any store reads them, so a UI test starts
    /// from the scenario. Launch arguments live in the argument domain, which stays.
    private static func resetDemoState(_ directory: URL) {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "resetDemoState") {
            try? FileManager.default.removeItem(at: directory)
            if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        }
        #endif
    }

    /// Like the feed, the text always comes from the site: the `mock` catalogue's articles are never
    /// listed, so `MockArticleContentSource` would fail every article of the live feed.
    private static func siteArticleContent(_ directory: URL) -> any ArticleContentSource {
        #if DEBUG
        // Debug builds only: `-articleContentSource mock` serves the demo articles' text (UI tests, no network).
        if UserDefaults.standard.string(forKey: "articleContentSource") == "mock" { return MockArticleContentSource() }
        #endif
        return CachedArticleContentSource(
            wrapping: SitePageArticleContentSource(), directory: excludedFromBackup(
                directory.appending(path: "Offline/Articles")))
    }

    /// Debug builds only: `-colocatedFestivals YES` serves two upcoming festivals at one place instead of the demo
    /// ones (UI tests of the cluster list).
    private static func colocatedFestivals(_ source: any FestivalSource) -> any FestivalSource {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "colocatedFestivals") {
            return ColocatedFestivals()
        }
        #endif
        return source
    }

    /// Snapshot reads the nightly snapshot and refreshes it once at launch (offline or failing, the copy on the
    /// device stays); mock and backoffice (not built yet) serve the demo.
    private static func catalog(_ kind: DataSourceKind) -> CatalogSources {
        guard kind == .snapshot else {
            return CatalogSources(
                festivals: colocatedFestivals(MockFestivalSource()), lineups: MockLineupSource(),
                artists: MockArtistSource())
        }
        let store = snapshotStore()
        Task { _ = try? await store.refresh() }
        return CatalogSources(
            festivals: SnapshotFestivalSource(store: store), lineups: SnapshotLineupSource(store: store),
            artists: SnapshotArtistSource(store: store))
    }

    private struct CatalogSources {
        let festivals: any FestivalSource
        let lineups: any LineupSource
        let artists: any ArtistSource
    }

    /// The nightly snapshot, kept in Caches: it can be downloaded again.
    private static func snapshotStore() -> SnapshotStore {
        let base = Bundle.main.object(forInfoDictionaryKey: "EF_SNAPSHOT_URL") as? String
        return SnapshotStore(
            baseURL: URL(string: base ?? "") ?? URL(string: "https://invalid.example")!,
            directory: URL.cachesDirectory.appending(path: "EspritFestivalier/Snapshot"),
            fetch: { url in try await URLSession.shared.data(from: url).0 })
    }

    @MainActor init(kind: DataSourceKind) {
        deviceRegistrar = Self.apiURL(kind: kind).map { api in
            HTTPDeviceRegistrar(endpoint: api, post: { try await URLSession.shared.data(for: $0) })
        }
        // Articles always come from the live site feed, whatever the data source.
        let feed = SiteFeed()
        articleFeed = feed
        articles = RSSArticleSource(load: { try await feed.data() })
        let directory = URL.applicationSupportDirectory.appending(path: "EspritFestivalier")
        Self.resetDemoState(directory)
        let offline = OfflineCache(directory: directory.appending(path: "Offline"), fetchImage: OfflineImage.fetch)
        self.offline = offline
        articleContent = Self.siteArticleContent(directory)
        // Articles are the site's, so their authors are too: never `MockAuthorSource`, whose slugs are not the site's.
        authorPages = SitePageAuthorSource()
        knownAuthors = KnownAuthorsStore()
        let catalog: any FestivalSource
        let sources = Self.catalog(kind)
        catalog = sources.festivals
        lineups = sources.lineups
        artists = sources.artists
        isDemo = kind != .snapshot
        let (auth, sync) = Self.mockAccount(directory)
        // Every screen reads a favorite's sheet through the offline copy (STORY-008).
        festivals = OfflineFestivalSource(source: catalog, cache: offline)
        let favoritesStore = FavoritesStore(directory: directory)
        let picksStore = PicksStore(directory: directory)
        // Like the reactions: `going.json` sits in the folder the account deletion erases.
        let socialService = MockSocialService(directory: directory, auth: auth, festivals: catalog, now: { appNow() })
        notifications = NotificationsModel(
            directory: directory, picks: picksStore, favorites: favoritesStore, articles: articles,
            scheduler: NotificationScheduler(festivals: festivals, artists: artists, offline: offline),
            socialNotifier: SocialNotifier(directory: directory, events: { try await socialService.events() })
        )
        let (reads, audience) = Self.audienceMeter(directory, kind: kind)
        self.audience = audience
        favorites = FavoritesModel(
            store: favoritesStore, offline: offline, festivals: festivals, notifications: notifications,
            onAdded: { id in Task { try? await audience.record(.favoriteAdd, festival: id, at: .now) } })
        picks = PicksModel(store: picksStore, notifications: notifications)
        // Demo counts only with the demo data; the account deletion erases both files with the folder.
        reactions = LocalReactionService(directory: directory, demoCounts: kind == .mock)
        social = SocialModel(service: socialService, favorites: favorites, now: { appNow() })
        favorites.social = social
        self.socialService = socialService
        invitations = InvitationsModel(service: socialService, social: social, festivals: catalog, now: { appNow() })
        friends = FriendsModel(service: socialService, isDemo: isDemo)
        findability = FindabilityModel(service: socialService)
        linkOpener = FriendLinkOpener(service: socialService, isDemo: isDemo)
        festivalOpener = FestivalLinkOpener(source: festivals)
        contacts = Self.addressBook()
        // ponytail: the contests are demo data: real data (`.snapshot`) shows none until the back office has them.
        (contests, contestStore) = Self.contestSources(kind, directory)
        account = AccountModel(
            auth: auth, sync: sync, favorites: favorites, picks: picks, notifications: notifications,
            reactions: reactions, reads: reads, social: social, socialService: socialService,
            contestStore: contestStore)
    }

    private static func contestSources(_ kind: DataSourceKind, _ directory: URL) -> (any ContestSource, ContestStore) {
        (kind == .snapshot ? NoContests() : MockContestSource(),
         ContestStore(directory: directory, now: { appNow() }, calendar: calendar))
    }

    /// ponytail: mock account for every kind until the Better Auth client (STORY-021) and the
    /// `/v1/me/sync` client (STORY-023) replace them. The deletion erases this whole folder.
    private static func mockAccount(_ directory: URL) -> (any AuthService, any SyncService) {
        (MockAuthService(directory: directory.appending(path: "Account"), userDataDirectories: [directory]),
         NoopSyncService())
    }

    /// The Worker's base URL; only real data (`.snapshot`) talks to it.
    static func apiURL(kind: DataSourceKind) -> URL? {
        let value = Bundle.main.object(forInfoDictionaryKey: "EF_API_URL") as? String
        guard kind == .snapshot, let api = value.flatMap({ URL(string: $0) }), api.scheme != nil else { return nil }
        return api
    }

    /// The article reads and the meter that sends them with the festival events (STORY-030).
    /// Only real data (`.snapshot`) reaches the server: mock, demo and UI tests never do.
    private static func audienceMeter(_ directory: URL, kind: DataSourceKind) -> (ReadCounter, AudienceMeter) {
        let reads = ReadCounter(directory: directory)
        let sender: any AudienceSender
        if let api = apiURL(kind: kind) {
            sender = HTTPAudienceSender(endpoint: api, post: { try await URLSession.shared.data(for: $0) })
        } else {
            sender = UnconfiguredAudienceSender()
        }
        return (reads, AudienceMeter(directory: directory, reads: reads, sender: sender))
    }

    /// A copy of public data: it can be downloaded again, so it stays out of iCloud backups.
    private static func excludedFromBackup(_ folder: URL) -> URL {
        var folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var excluded = URLResourceValues()
        excluded.isExcludedFromBackup = true
        try? folder.setResourceValues(excluded)
        return folder
    }

    /// Festival dates are read on the Paris calendar, in French.
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "fr_FR")
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        return calendar
    }()

    /// Mes festivals: the catalogue, or offline the stored favorites. Other screens keep their error
    /// state, so they never pass the favorites off as the whole catalogue.
    func myFestivals() async throws -> [Festival] {
        do {
            return try await festivals.festivals(updatedSince: nil)
        } catch {
            let stored = await offline.storedFestivals()
            if stored.isEmpty { throw error }
            return stored
        }
    }

    /// Festivals, lineups and the artists the lineups name: what E1, E7 and E8 are built from.
    func lineupData() async throws -> LineupData {
        async let festivals = festivals.festivals(updatedSince: nil)
        let lineups = try await lineups.lineups()
        let artists = try await artists.artists(ids: Array(Set(lineups.flatMap(\.artistIds))))
        return LineupData(festivals: try await festivals, lineups: lineups, artists: artists)
    }

    /// Reads `EF_DATA_SOURCE`; a missing or unknown value means `mock`.
    @MainActor init(bundle: Bundle = .main) {
        let value = bundle.object(forInfoDictionaryKey: "EF_DATA_SOURCE") as? String ?? ""
        self.init(kind: DataSourceKind(rawValue: value) ?? .mock)
    }
}

/// A festival source whose detail falls back to the offline copy of a favorite.
struct OfflineFestivalSource: FestivalSource {
    let source: any FestivalSource
    let cache: OfflineCache

    func festivals(updatedSince: Date?) async throws -> [Festival] {
        try await source.festivals(updatedSince: updatedSince)
    }

    func festival(id: Festival.ID) async throws -> FestivalDetail {
        try await cache.festival(id: id, from: source)
    }
}

/// Now, or in debug builds `-fakeNow 2026-12-02T18:30:00+01:00` (simulator runs, screenshots).
func appNow(_ date: Date = Date()) -> Date {
    #if DEBUG
    if let text = UserDefaults.standard.string(forKey: "fakeNow"), let fake = try? Date(text, strategy: .iso8601) {
        return fake
    }
    #endif
    return date
}

/// No contest: the real data has none yet.
private struct NoContests: ContestSource {
    func contests() async throws -> [Contest] { [] }
}

struct LineupData {
    let festivals: [Festival]
    let lineups: [Lineup]
    let artists: [Artist]
}

#if DEBUG
/// Only two festivals, in Ajaccio, on the same coordinates. The demo ones are left out: at the zoom of the whole map
/// they would form clusters of their own, and a test could not tell which cluster it touches.
private struct ColocatedFestivals: FestivalSource {
    private static let extra: [Festival] = ["Ajaccio Sound", "Ajaccio Jazz"].enumerated().map { index, name in
        Festival(
            id: "colocated-\(index)", name: name, city: "Ajaccio", latitude: 41.9192, longitude: 8.7386,
            startDate: Date(timeIntervalSince1970: 1_812_000_000 + Double(index) * 86_400),
            endDate: Date(timeIntervalSince1970: 1_812_086_400 + Double(index) * 86_400))
    }

    func festivals(updatedSince: Date?) async throws -> [Festival] {
        Self.extra
    }

    func festival(id: Festival.ID) async throws -> FestivalDetail {
        guard let festival = Self.extra.first(where: { $0.id == id }) else { throw SourceError.festivalNotFound(id) }
        return FestivalDetail(festival: festival, stages: [], performances: [])
    }
}
#endif
