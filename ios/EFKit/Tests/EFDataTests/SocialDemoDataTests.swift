import Foundation
import Testing
import EFDomain

// STORY-068: `social-demo.json`, embedded next to the demo catalogue. ADR-008 §5: 12 simulated
// people with id, pseudo, displayName, friendCode, phone in the range reserved for fiction
// (06 39 98 00 00 to 06 39 98 99 99, ARCEP), the demo festivals they go to, and the two fixed answers
// `acceptsRequests` and `acceptsInvitations`. PRD FR-038: "numéros simulés pris dans la plage
// réservée à la fiction (06 39 98 …)".
// Chosen schema: a JSON array of 12 objects with exactly those keys; `phone` is E.164
// ("+33639981234"); `festivals` is an array of festival ids of festivals.json.
// The file is read from the source tree: the resource must exist at
// ios/EFKit/Sources/EFData/Resources/social-demo.json (next to festivals.json).

private let resource = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "Sources/EFData/Resources/social-demo.json")

private func people() throws -> [[String: Any]] {
    let data = try Data(contentsOf: resource)
    return try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
}

@Suite struct SocialDemoDataTests {
    @Test func thereAreTwelveSimulatedPeople() throws {
        #expect(try people().count == 12)
    }

    @Test func everyPhoneNumberIsInTheRangeReservedForFiction() throws {
        for person in try people() {
            let phone = try #require(person["phone"] as? String, "no phone in \(person)")
            let digits = try #require(Int(phone.dropFirst(3)), "not E.164 french: \(phone)")
            #expect(phone.hasPrefix("+33"), "\(phone)")
            #expect((639_980_000...639_989_999).contains(digits), "\(phone) is outside +33 6 39 98 00 00 to 99 99")
            #expect(PhoneNumber(phone)?.value == phone)
        }
    }

    @Test func identifiersPseudosPhonesAndFriendCodesAreUnique() throws {
        let all = try people()
        for key in ["id", "pseudo", "phone", "friendCode"] {
            let values = all.compactMap { $0[key] as? String }
            #expect(values.count == 12, "\(key) missing somewhere")
            #expect(Set(values).count == 12, "\(key) is not unique")
        }
    }

    @Test func everyPseudoIsValidAndEveryNameIsShort() throws {
        for person in try people() {
            #expect(Pseudo(try #require(person["pseudo"] as? String)) != nil)
            let name = try #require(person["displayName"] as? String)
            #expect((1...30).contains(name.count))
        }
    }

    @Test func everyPersonHasTheFixedAnswersAndAtLeastOneDemoFestival() throws {
        let known = Set(try demoFestivalIDsSync())
        for person in try people() {
            #expect(person["acceptsRequests"] is Bool)
            #expect(person["acceptsInvitations"] is Bool)
            let festivals = try #require(person["festivals"] as? [String])
            #expect(!festivals.isEmpty)
            #expect(Set(festivals).isSubset(of: known), "unknown festival in \(festivals)")
        }
    }

    @Test func someRefuseAndSomeAcceptSoTheScenariosCanShowBothAnswers() throws {
        let all = try people()
        for key in ["acceptsRequests", "acceptsInvitations"] {
            let values = all.compactMap { $0[key] as? Bool }
            #expect(values.contains(true) && values.contains(false), "\(key) is the same for everybody")
        }
    }
}

private func demoFestivalIDsSync() throws -> [String] {
    let festivals = resource.deletingLastPathComponent().appending(path: "festivals.json")
    let json = try JSONSerialization.jsonObject(with: Data(contentsOf: festivals))
    let list = try #require(json as? [[String: Any]])
    return list.compactMap { ($0["festival"] as? [String: Any])?["id"] as? String ?? $0["id"] as? String }
}
