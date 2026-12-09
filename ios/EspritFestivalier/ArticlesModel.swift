import EFData
import EFDomain
import Foundation
import Observation

@MainActor @Observable
final class ArticlesModel {
    enum State {
        case loading
        case loaded([Article])
        case failed
    }

    /// Chip label (plural) and the category it shows; `nil` is "Tout".
    static let chips: [(label: String, category: Article.Category?)] = [
        ("Tout", nil), ("Live reports", .liveReport), ("Programmations", .programmation),
        ("Interviews", .interview), ("Actus", .actu), ("Guides", .guide),
        ("Décryptages", .decryptage), ("Chroniques", .chronique)
    ]

    private(set) var state = State.loading
    /// Set when the shown articles come from the copy kept on the device.
    private(set) var offlineSince: Date?
    var category: Article.Category? {
        didSet { if category != oldValue { startArchive() } }
    }
    /// The shown section's feed articles, then its older ones; nil under « Tout ». New with each chip and refresh.
    private(set) var archive: CategoryArchiveModel?
    private let source: any ArticleSource
    private let lists: any ArticleListSource
    private let feed: SiteFeed?

    init(source: any ArticleSource, lists: any ArticleListSource, feed: SiteFeed?) {
        self.source = source
        self.lists = lists
        self.feed = feed
    }

    func load() async {
        do {
            state = .loaded(try await source.articles(category: nil))
            offlineSince = await feed?.offlineSince
            startArchive()
        } catch is CancellationError {
            // A cancelled pull-to-refresh keeps what is shown.
        } catch {
            state = .failed
        }
    }

    var shown: [Article] {
        guard case .loaded(let articles) = state else { return [] }
        guard let category else { return articles }
        return articles.filter { $0.category == category }
    }

    private func startArchive() {
        archive = category.map { CategoryArchiveModel(category: $0, feed: shown, source: lists) }
    }
}
