import Foundation
import Testing
import EFDomain
import EFData

// Decision 2026-12-10: a festival known only by its period is never "over" (nothing says it is), so I can invite
// to it once I go; in the E20 list it comes after the dated festivals, by period then name.
// Uses the mock service's festival ids ("hellfest", "trans-musicales") for the going state only.

@MainActor
private final class NoFavorites: FavoriteSetting {
    func contains(_ id: Festival.ID) -> Bool { false }
    func setFavorite(_ id: Festival.ID, _ isFavorite: Bool) async {}
}

private let today = try! Date("2026-12-04T12:00:00+01:00", strategy: .iso8601)

private func period(_ id: String, _ period: FestivalTiming.Period = .saison) -> Festival {
    Festival(id: id, name: id, city: "Ville", latitude: 48, longitude: 2, timing: .period(period))
}

@MainActor
private func model(_ device: Device) -> SocialModel {
    SocialModel(service: device.service, favorites: NoFavorites(), now: { today })
}

@MainActor
@Suite struct PeriodFestivalSocialTests {
    @Test func iCanInviteToAPeriodFestivalIGoTo() async throws {
        let (device, _) = try await deviceWithProfile()
        let social = model(device)
        await social.load()

        await social.setGoing(true, festival: "hellfest")

        #expect(social.canInvite(to: period("hellfest")))
    }

    @Test func aPeriodFestivalIsOfferedAfterTheDatedOnesByPeriodThenName() async throws {
        let (device, _) = try await deviceWithProfile()
        let social = model(device)
        await social.load()
        let dated = Festival(
            id: "trans-musicales", name: "Trans", city: "Rennes", latitude: 48, longitude: -1.6,
            timing: .dates(start: today.addingTimeInterval(86_400 * 30), end: today.addingTimeInterval(86_400 * 32)))
        let late = period("hellfest", .apresSaison)
        for id in ["hellfest", "trans-musicales"] { await social.setGoing(true, festival: id) }

        // Noah (demo-user-04) goes to neither.
        let offered = await social.festivalsToInvite("demo-user-04", among: [late, dated])

        #expect(offered.map(\.id) == ["trans-musicales", "hellfest"])
    }
}
