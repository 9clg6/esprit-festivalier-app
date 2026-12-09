import Foundation
import Testing
import EFDomain

// STORY-077: "Réglages « Invitations » et « Amis » dans E12, compris dans l'export" (sprint plan), FR-045,
// FR-010 ("Chaque type de notification se coupe"). Stored with the other switches.
//
// API the implementer provides (EFDomain, NotificationPreferences):
//   var invitations: Bool     // default true; init(... invitations: Bool = true, friends: Bool = true) appended last
//   var friends: Bool         // default true
//   var exportFlags: [String: Bool]   // what "Exporter mes données" writes under `notifications` (moved from
//       NotificationsModel.exportFlags, same keys: festivalJ7, festivalJ1, concerts, articles.<category>)
//       plus "invitations" and "friends"

@Suite struct NotificationPreferencesSocialTests {
    @Test func aFileSavedByAnOlderBuildGetsBothSwitchesOn() throws {
        let old = Data(#"{"festivalJ7":false,"festivalJ1":true,"concerts":true,"articleCategories":[]}"#.utf8)

        let decoded = try JSONDecoder().decode(NotificationPreferences.self, from: old)

        #expect(decoded.invitations)
        #expect(decoded.friends)
        #expect(!decoded.festivalJ7)
    }

    @Test func theSwitchesSurviveAnEncodeAndDecode() throws {
        var preferences = NotificationPreferences()
        preferences.invitations = false

        let back = try JSONDecoder().decode(
            NotificationPreferences.self, from: JSONEncoder().encode(preferences))

        #expect(!back.invitations)
        #expect(back.friends)
    }

    @Test func theExportCarriesBothSwitches() {
        var preferences = NotificationPreferences()
        preferences.friends = false

        let flags = preferences.exportFlags

        #expect(flags["invitations"] == true)
        #expect(flags["friends"] == false)
    }

    @Test func theExportKeepsTheOtherSwitches() {
        let flags = NotificationPreferences().exportFlags

        #expect(flags["festivalJ7"] == true)
        #expect(flags["festivalJ1"] == true)
        #expect(flags["concerts"] == true)
        #expect(flags["articles.\(Article.Category.programmation.rawValue)"] == true)
    }
}
