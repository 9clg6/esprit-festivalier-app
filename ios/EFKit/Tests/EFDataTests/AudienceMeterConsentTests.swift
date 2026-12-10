import Foundation
import Testing
import EFDomain
import EFData

// STORY-030 consent (NFR-005, "respect du consentement"; CNIL exemption for anonymous aggregated
// measurement): « Mesure d'audience anonyme » is ON by default, the user can turn it off.
// Assumed API (EFData), on `AudienceMeter` (see AudienceMeterTests.swift):
//   var isEnabled: Bool { get async }                  // true on a fresh install
//   func setEnabled(_ on: Bool) async throws           // persisted in the meter's directory, kept across instances
// Decisions specified here:
// - OFF: `record` and `articleShown` write nothing (not in `pending`, not in the files); the events already
//   queued, festival and article reads alike, are cleared at the moment it is turned off; `flush` sends nothing;
// - turned back ON: recording starts again, with an empty queue (what was cleared does not come back);
// - the choice survives a relaunch, either way.

@Suite struct AudienceMeterConsentTests {
    @Test func measurementIsOnByDefault() async {
        #expect(await makeMeter().isEnabled)
    }

    @Test func turningItOffRecordsNothing() async throws {
        let meter = makeMeter()
        try await meter.setEnabled(false)

        try await meter.record(.festivalView, festival: "a", at: audienceNoon)
        try await meter.articleShown(ArticleKey(rawValue: "1"), fullText: true, at: audienceNoon)

        #expect(await !meter.isEnabled)
        #expect(await meter.pending.isEmpty)
    }

    @Test func turningItOffClearsWhatWasQueued() async throws {
        let meter = makeMeter()
        try await meter.record(.favoriteAdd, festival: "a", at: audienceNoon)
        try await meter.articleShown(ArticleKey(rawValue: "1"), fullText: true, at: audienceNoon)

        try await meter.setEnabled(false)

        #expect(await meter.pending.isEmpty)
    }

    @Test func theClearedQueueStaysClearedAfterARelaunchAndWhenTurnedBackOn() async throws {
        let directory = temporaryDirectory()
        let meter = makeMeter(in: directory)
        try await meter.record(.favoriteAdd, festival: "a", at: audienceNoon)
        try await meter.articleShown(ArticleKey(rawValue: "1"), fullText: true, at: audienceNoon)
        try await meter.setEnabled(false)

        let relaunched = makeMeter(in: directory)
        try await relaunched.setEnabled(true)

        #expect(await relaunched.pending.isEmpty)
    }

    @Test func turnedBackOnItRecordsAgain() async throws {
        let meter = makeMeter()
        try await meter.setEnabled(false)
        try await meter.setEnabled(true)

        try await meter.record(.festivalView, festival: "a", at: audienceNoon)

        #expect(await meter.pending == [.festival(.festivalView, "a", day: "2026-06-19")])
    }

    @Test(arguments: [true, false])
    func theChoiceSurvivesARelaunch(on: Bool) async throws {
        let directory = temporaryDirectory()
        try await makeMeter(in: directory).setEnabled(on)

        #expect(await makeMeter(in: directory).isEnabled == on)
    }

    @Test func flushSendsNothingWhenMeasurementIsOff() async throws {
        let sender = RecordingAudienceSender()
        let meter = makeMeter(sender: sender)
        try await meter.record(.festivalView, festival: "a", at: audienceNoon)
        try await meter.setEnabled(false)

        try await meter.flush()

        #expect(sender.batches.isEmpty)
    }
}
