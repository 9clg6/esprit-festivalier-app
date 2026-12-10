import EFDomain
import Foundation

/// The one door for anonymous audience events (STORY-030, FR-026, NFR-005): festival events queued in
/// `audience-events.json`, article reads in the `ReadCounter`, sent together by `flush`. The user can turn
/// it off (on by default): nothing is recorded, and what was queued is dropped.
public actor AudienceMeter {
    public static let queueLimit = 500

    private let url: URL
    private let consentURL: URL
    private var file: LocalJSONFile<AudienceEvent>
    private var events: [AudienceEvent]
    private var enabled: Bool
    private let reads: ReadCounter
    private let sender: any AudienceSender
    private let now: @Sendable () -> Date

    public init(
        directory: URL, reads: ReadCounter, sender: any AudienceSender, now: @escaping @Sendable () -> Date = { Date() }
    ) {
        url = directory.appending(path: "audience-events.json")
        consentURL = directory.appending(path: "audience-consent.json")
        var file = LocalJSONFile<AudienceEvent>(url)
        events = file.read()
        self.file = file
        enabled = (try? Data(contentsOf: consentURL)) != Data("false".utf8)
        self.reads = reads
        self.sender = sender
        self.now = now
    }

    public var isEnabled: Bool { enabled }

    /// Festival events in order, then the article reads; reading it changes nothing.
    public var pending: [AudienceEvent] {
        get async { events + (await reads.pending).map { .article($0.articleId, day: $0.day) } }
    }

    public func record(_ kind: AudienceEvent.Kind, festival: Festival.ID, at date: Date) throws {
        guard enabled, kind != .articleView else { return }
        let added = events + [.festival(kind, festival, day: ReadCounter.parisDay(date))]
        try save(Array(added.suffix(Self.queueLimit)))
    }

    public func articleShown(_ article: ArticleKey, fullText: Bool, at date: Date) async throws {
        guard enabled else { return }
        try await reads.articleShown(article, fullText: fullText, at: date)
    }

    /// One `send` with everything pending; a failure keeps it all for the next flush.
    public func flush() async throws {
        guard enabled else { return }
        let sentEvents = events.count
        let sentReads = await reads.pending
        let batch = events + sentReads.map { .article($0.articleId, day: $0.day) }
        guard !batch.isEmpty else { return }
        try await sender.send(batch)
        // An event recorded while sending is behind the ones sent; turning it off meanwhile emptied the queue.
        try save(Array(events.dropFirst(min(sentEvents, events.count))))
        try await reads.acknowledge(sentReads)
    }

    /// Off: the queue is dropped and the reads waiting count as sent; their day stays used up.
    public func setEnabled(_ on: Bool) async throws {
        guard on != enabled else { return }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data((on ? "true" : "false").utf8).write(to: consentURL, options: .atomic)
        enabled = on
        guard !on else { return }
        try save([])
        try await reads.acknowledge(await reads.pending)
    }

    /// An atomic write replaces the file and loses the backup flag: it is set again each time.
    private func save(_ updated: [AudienceEvent]) throws {
        try file.write(updated, now: now())
        events = updated
        var excluded = URLResourceValues()
        excluded.isExcludedFromBackup = true
        var url = url
        try url.setResourceValues(excluded)
    }
}
