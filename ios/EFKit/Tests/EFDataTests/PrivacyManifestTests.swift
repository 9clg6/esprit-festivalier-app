import Foundation
import Testing

// STORY-078, FR-047 / NFR-005: "PrivacyInfo.xcprivacy inchangé tant que rien ne part". The social code is a
// mock: nothing leaves the device, so the manifest says no tracking, no tracking domain, no collected data
// type, and one required-reason API (UserDefaults, CA92.1). Whoever sends something (the server, FR-047 last
// criterion) changes the manifest and this spec in the same commit, on purpose.
// "Aucun appel réseau dans le social" is checked by the SwiftLint custom rule `no_network_in_social`
// (.swiftlint.yml), run by `swiftlint --strict` in CI.

private let manifest = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "EspritFestivalier/PrivacyInfo.xcprivacy")

@Suite struct PrivacyManifestTests {
    private func plist() throws -> [String: Any] {
        try #require(
            try PropertyListSerialization.propertyList(from: Data(contentsOf: manifest), format: nil) as? [String: Any])
    }

    @Test func nothingIsTracked() throws {
        let plist = try plist()

        #expect(plist["NSPrivacyTracking"] as? Bool == false)
        #expect((plist["NSPrivacyTrackingDomains"] as? [Any])?.isEmpty == true)
    }

    @Test func noDataTypeIsCollectedWhileNothingLeavesTheDevice() throws {
        #expect((try plist()["NSPrivacyCollectedDataTypes"] as? [Any])?.isEmpty == true)
    }

    @Test func onlyUserDefaultsIsDeclaredAsARequiredReasonAPI() throws {
        let apis = try #require(try plist()["NSPrivacyAccessedAPITypes"] as? [[String: Any]])

        #expect(apis.count == 1)
        #expect(apis.first?["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryUserDefaults")
        #expect(apis.first?["NSPrivacyAccessedAPITypeReasons"] as? [String] == ["CA92.1"])
    }
}
