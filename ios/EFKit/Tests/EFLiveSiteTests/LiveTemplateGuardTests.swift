import EFData
import EFDomain
import Foundation
import Testing

// STORY-060: the site's template can change under the reader without a line of ours changing. Every night the
// 3 newest articles of the live feed go through the real reader; a missing title, body or author fails the job.
// Offline by default: run with `EF_LIVE_SITE=1 swift test --filter EFLiveSiteTests`.

private let liveSite = ProcessInfo.processInfo.environment["EF_LIVE_SITE"] == "1"

@Suite(.enabled(if: liveSite, "set EF_LIVE_SITE=1 to read the live site"))
struct LiveTemplateGuardTests {
    private static let minimumBodyLength = 200

    @Test func theThreeNewestArticlesOfTheFeedAreReadWithTitleBodyAndAuthor() async throws {
        let feed = SiteFeed(cacheURL: FileManager.default.temporaryDirectory.appending(path: "ef-live-\(UUID()).xml"))
        let newest = try await RSSArticleSource(load: { try await feed.data() }).articles(category: nil).prefix(3)
        #expect(newest.count == 3, "the live feed lists fewer than 3 readable articles")

        let reader = SitePageArticleContentSource()
        for item in newest {
            let url = item.link.absoluteString
            let content: ArticleContent
            do {
                content = try await reader.content(at: item.link)
            } catch {
                Issue.record("\(url): the reader could not read the page (\(error))")
                continue
            }
            #expect(!content.title.trimmed.isEmpty, "\(url): title is missing")
            #expect(
                content.bodyText.count > Self.minimumBodyLength,
                "\(url): body is missing or too short (\(content.bodyText.count) characters)")
            #expect(content.author.map { !$0.name.trimmed.isEmpty } ?? false, "\(url): author is missing")
        }
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

private extension ArticleContent {
    /// The text a reader sees: paragraphs, headings, quotes and lists.
    var bodyText: String {
        func text(_ runs: [InlineRun]) -> String { runs.map(\.text).joined() }
        return blocks.map { block -> String in
            switch block {
            case .paragraph(let runs), .heading(_, let runs), .quote(let runs, _): text(runs)
            case .list(_, let items): items.map(text).joined(separator: " ")
            default: ""
            }
        }.joined(separator: " ").trimmed
    }
}
