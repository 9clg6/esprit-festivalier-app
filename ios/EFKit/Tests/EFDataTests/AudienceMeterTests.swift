import Foundation
import Testing
import EFDomain
import EFData

// STORY-030 « Mesure d'audience anonyme »: the local queue and the batch send (FR-026, FR-036, NFR-005).
// `ReadCounter` stays the article_view queue (one read per article per Paris day, 30 days, acknowledge):
// `AudienceMeter` is the one door for every event, takes the article reads from it and adds the festival
// events in its own file `audience-events.json` (same directory, out of the backup, like `reads.json`).
// Assumed API (EFData):
//   actor AudienceMeter {
//     static let queueLimit = 500
//     init(directory: URL, reads: ReadCounter, sender: any AudienceSender, now: @escaping @Sendable () -> Date = { Date() })
//     func record(_ kind: AudienceEvent.Kind, festival: Festival.ID, at date: Date) throws   // not .articleView
//     func articleShown(_ article: ArticleKey, fullText: Bool, at date: Date) async throws    // via ReadCounter
//     var pending: [AudienceEvent] { get async }   // festival events in order, then the article reads; changes nothing
//     func flush() async throws                    // one `send` with everything pending
//   }
// Decisions specified here:
// - the day of an event is the Paris day of `date` (2026-06-19T22:30Z is 2026-06-20);
// - `flush` sends ALL pending events in ONE call; nothing pending (or measurement off): no call at all;
// - success: what was sent leaves the queue, an event recorded while sending stays; failure: `flush` throws,
//   every event stays and the next flush sends them again;
// - the queue keeps at most `queueLimit` = 500 festival events, the oldest dropped first;
// - the queue survives a relaunch (a new meter on the same directory).

private func festivalIds(_ events: [AudienceEvent]) -> [String] { events.compactMap(\.festivalId) }

@Suite struct AudienceMeterQueueTests {
    @Test func aRecordedEventWaitsWithTheParisDayOfTheMoment() async throws {
        let meter = makeMeter()

        try await meter.record(.ticketClick, festival: "hellfest-2026", at: try Date("2026-06-19T22:30:00Z", strategy: .iso8601))

        #expect(await meter.pending == [.festival(.ticketClick, "hellfest-2026", day: "2026-06-20")])
    }

    @Test func readingThePendingEventsChangesNothing() async throws {
        let meter = makeMeter()
        try await meter.record(.festivalView, festival: "a", at: audienceNoon)

        _ = await meter.pending

        #expect(await meter.pending.count == 1)
    }

    @Test func aFullTextArticleReadJoinsTheFestivalEventsInTheSameBatch() async throws {
        let sender = RecordingAudienceSender()
        let meter = makeMeter(sender: sender)
        try await meter.record(.favoriteAdd, festival: "a", at: audienceNoon)
        try await meter.articleShown(ArticleKey(rawValue: "10675"), fullText: true, at: audienceNoon)

        try await meter.flush()

        #expect(sender.batches == [[
            .festival(.favoriteAdd, "a", day: "2026-06-19"), .article(ArticleKey(rawValue: "10675"), day: "2026-06-19")
        ]])
    }

    @Test func anExcerptIsNotAnArticleView() async throws {
        let meter = makeMeter()

        try await meter.articleShown(ArticleKey(rawValue: "10675"), fullText: false, at: audienceNoon)

        #expect(await meter.pending.isEmpty)
    }

    @Test func theSameArticleTwiceTheSameDayIsOneEvent() async throws {
        let meter = makeMeter()

        try await meter.articleShown(ArticleKey(rawValue: "10675"), fullText: true, at: audienceNoon)
        try await meter.articleShown(ArticleKey(rawValue: "10675"), fullText: true, at: audienceNoon)

        #expect(await meter.pending.count == 1)
    }

    @Test func theQueueSurvivesARelaunch() async throws {
        let directory = temporaryDirectory()
        try await makeMeter(in: directory).record(.discountUse, festival: "a", at: audienceNoon)

        #expect(await makeMeter(in: directory).pending == [.festival(.discountUse, "a", day: "2026-06-19")])
    }

    @Test func theQueueFileStaysOutOfTheBackup() async throws {
        let directory = temporaryDirectory()
        try await makeMeter(in: directory).record(.festivalView, festival: "a", at: audienceNoon)

        let file = directory.appending(path: "audience-events.json")
        let values = try file.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
    }

    @Test func theQueueKeepsTheLast500EventsAndDropsTheOldest() async throws {
        let meter = makeMeter()
        let limit = AudienceMeter.queueLimit
        #expect(limit == 500)

        for index in 0..<(limit + 3) { try await meter.record(.festivalView, festival: "f\(index)", at: audienceNoon) }

        let ids = festivalIds(await meter.pending)
        #expect(ids.count == limit)
        #expect(ids.first == "f3")
        #expect(ids.last == "f\(limit + 2)")
    }
}

@Suite struct AudienceMeterSendTests {
    @Test func flushSendsEverythingInOneCallAndEmptiesTheQueue() async throws {
        let sender = RecordingAudienceSender()
        let meter = makeMeter(sender: sender)
        try await meter.record(.festivalView, festival: "a", at: audienceNoon)
        try await meter.record(.ticketClick, festival: "b", at: audienceNoon)

        try await meter.flush()

        #expect(sender.batches.count == 1)
        #expect(festivalIds(sender.batches[0]) == ["a", "b"])
        #expect(await meter.pending.isEmpty)
    }

    @Test func sentEventsDoNotComeBackAfterARelaunch() async throws {
        let directory = temporaryDirectory()
        let meter = makeMeter(in: directory)
        try await meter.record(.festivalView, festival: "a", at: audienceNoon)
        try await meter.articleShown(ArticleKey(rawValue: "1"), fullText: true, at: audienceNoon)
        try await meter.flush()

        #expect(await makeMeter(in: directory).pending.isEmpty)
    }

    @Test func aSentArticleReadIsNotCountedAgainTheSameDay() async throws {
        let meter = makeMeter()
        try await meter.articleShown(ArticleKey(rawValue: "1"), fullText: true, at: audienceNoon)
        try await meter.flush()

        try await meter.articleShown(ArticleKey(rawValue: "1"), fullText: true, at: audienceNoon)

        #expect(await meter.pending.isEmpty)
    }

    @Test func aFailedSendKeepsEveryEventAndSaysSo() async throws {
        let sender = RecordingAudienceSender()
        sender.fails = true
        let meter = makeMeter(sender: sender)
        try await meter.record(.festivalView, festival: "a", at: audienceNoon)
        try await meter.articleShown(ArticleKey(rawValue: "1"), fullText: true, at: audienceNoon)

        await #expect(throws: RecordingAudienceSender.Down.self) { try await meter.flush() }

        #expect(await meter.pending.count == 2)
    }

    @Test func afterAFailureTheNextFlushSendsTheSameEventsAgain() async throws {
        let sender = RecordingAudienceSender()
        sender.fails = true
        let meter = makeMeter(sender: sender)
        try await meter.record(.festivalView, festival: "a", at: audienceNoon)
        try? await meter.flush()
        sender.fails = false

        try await meter.flush()

        #expect(sender.batches.count == 2)
        #expect(sender.batches[1] == sender.batches[0])
        #expect(await meter.pending.isEmpty)
    }

    @Test func nothingToSendMeansNoCall() async throws {
        let sender = RecordingAudienceSender()

        try await makeMeter(sender: sender).flush()

        #expect(sender.batches.isEmpty)
    }

    @Test func anEventRecordedWhileSendingStaysForTheNextBatch() async throws {
        let sender = RecordingAudienceSender()
        let meter = makeMeter(sender: sender)
        try await meter.record(.festivalView, festival: "a", at: audienceNoon)
        sender.whileSending = { try? await meter.record(.favoriteAdd, festival: "late", at: audienceNoon) }

        try await meter.flush()

        #expect(festivalIds(sender.batches[0]) == ["a"])
        #expect(festivalIds(await meter.pending) == ["late"])
    }
}
