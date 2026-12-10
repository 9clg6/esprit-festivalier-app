import Foundation
import Testing
import EFDomain

// TestFlight feedback 2026-12-10: every tap on a map pin took 2 s because FestivalList.sections is recomputed
// and is quadratic when thousands of period-only festivals land in one section (3 258 real festivals: 1.88 s).
// Need: sections() stays fast on a real-size catalogue. Helpers: FestivalPeriodSupport.swift.

private func catalogue(periodOnly: Int, dated: Int) -> [Festival] {
    let months = ["2027-06", "2027-07", "2027-08", "2027-09"]
    return (0..<periodOnly).map { periodFestival("period-\($0)") }
        + (0..<dated).map {
            let month = months[$0 % months.count]
            return datedFestival("dated-\($0)", from: "\(month)-10T00:00:00+02:00", to: "\(month)-12T23:59:00+02:00")
        }
}

@Suite struct FestivalListPerformanceTests {
    @Test func aRealSizeCatalogueIsSectionedWithoutDelay() {
        let festivals = catalogue(periodOnly: 5_000, dated: 200)

        let clock = ContinuousClock()
        var result: [FestivalListSection] = []
        let elapsed = clock.measure {
            result = FestivalList.sections(from: festivals, now: periodNow, calendar: periodParis)
        }

        // Behaviour is unchanged: nothing is lost, the period-only festivals share one section.
        #expect(result.reduce(0) { $0 + $1.festivals.count } == 5_200)
        #expect(result.map(\.festivals.count).max() == 5_000)
        #expect(elapsed < .milliseconds(200), "sections() took \(elapsed) for 5 200 festivals")
    }
}
