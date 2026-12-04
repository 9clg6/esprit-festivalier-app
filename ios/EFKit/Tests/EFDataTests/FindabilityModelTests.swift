import Foundation
import Testing
import EFDomain
import EFData

// STORY-073, « On peut me trouver par mon pseudo » and « par mon numéro » (E12 and E19; PRD FR-041, FR-042).
// Need: the pseudo setting is on by default; off, I am not found by pseudo. The number setting is off by default
// (separate consent, NFR-005): I give my number, confirm the 6-digit code (the demo code before the server), then it
// is on; I can remove it at any time; off, I am not found by number. One model serves E12 and E19.
// Assumed API (EFData):
//   @MainActor @Observable public final class FindabilityModel {
//     public enum NumberStep: Equatable { case off, waitingForCode(PhoneNumber), on }
//     public init(service: any SocialService)
//     public private(set) var byPseudo: Bool          // true until loaded otherwise
//     public private(set) var numberStep: NumberStep
//     public private(set) var isNumberInvalid: Bool   // the last number given was not a number
//     public private(set) var message: String?        // offline text, or why the code was refused
//     public func load() async
//     public func setByPseudo(_ findable: Bool) async // on failure the switch goes back, with `message`
//     public func sendNumberCode(_ text: String) async// invalid: isNumberInvalid, no code sent; else .waitingForCode
//     public func confirm(code: String) async         // wrong code: stays .waitingForCode, message set; right: .on
//     public func cancelNumber()                      // .waitingForCode -> .off
//     public func removeNumber() async                // .on -> .off
//   }

@MainActor
@Suite struct FindabilityModelTests {
    private func model(_ device: Device) -> (FindabilityModel, OfflineSwitch) {
        let (service, network) = switchable(device)
        return (FindabilityModel(service: service), network)
    }

    @Test func byDefaultFoundByPseudoNotByNumber() async throws {
        let (device, _) = try await deviceWithProfile()
        let (settings, _) = model(device)

        await settings.load()

        #expect(settings.byPseudo)
        #expect(settings.numberStep == .off)
    }

    @Test func switchingThePseudoOffIsKept() async throws {
        let (device, _) = try await deviceWithProfile()
        let (settings, _) = model(device)
        await settings.load()

        await settings.setByPseudo(false)

        #expect(!settings.byPseudo)
        #expect(try await device.service.me()?.findableByPseudo == false)
        let again = FindabilityModel(service: device.service)
        await again.load()
        #expect(!again.byPseudo)
    }

    @Test func switchingThePseudoOffOfflineGoesBackAndSays() async throws {
        let (device, _) = try await deviceWithProfile()
        let (settings, network) = model(device)
        await settings.load()
        network.isOffline = true

        await settings.setByPseudo(false)

        #expect(settings.byPseudo)
        #expect(settings.message == offlineText)
    }

    @Test func theNumberGoesOnAfterTheDemoCode() async throws {
        let (device, _) = try await deviceWithProfile()
        let (settings, _) = model(device)
        await settings.load()

        await settings.sendNumberCode("06 39 98 12 34")
        #expect(settings.numberStep == .waitingForCode(try #require(PhoneNumber("+33639981234"))))
        await settings.confirm(code: demoEmailCode)

        #expect(settings.numberStep == .on)
        #expect(try await device.service.me()?.hasVerifiedPhone == true)
    }

    @Test func aWrongCodeKeepsWaitingAndSaysSo() async throws {
        let (device, _) = try await deviceWithProfile()
        let (settings, _) = model(device)
        await settings.sendNumberCode("06 39 98 12 34")

        await settings.confirm(code: "123456")

        #expect(settings.numberStep == .waitingForCode(try #require(PhoneNumber("+33639981234"))))
        #expect(settings.message != nil)
        #expect(try await device.service.me()?.hasVerifiedPhone == false)
    }

    @Test func somethingThatIsNotANumberSendsNoCode() async throws {
        let (device, _) = try await deviceWithProfile()
        let (settings, _) = model(device)

        await settings.sendNumberCode("abc")

        #expect(settings.isNumberInvalid)
        #expect(settings.numberStep == .off)
    }

    @Test func cancellingTheCodeStepGoesBackToOff() async throws {
        let (device, _) = try await deviceWithProfile()
        let (settings, _) = model(device)
        await settings.sendNumberCode("06 39 98 12 34")

        settings.cancelNumber()

        #expect(settings.numberStep == .off)
    }

    @Test func theNumberCanBeRemovedAtAnyTime() async throws {
        let (device, _) = try await deviceWithProfile()
        let (settings, _) = model(device)
        await settings.sendNumberCode("06 39 98 12 34")
        await settings.confirm(code: demoEmailCode)

        await settings.removeNumber()

        #expect(settings.numberStep == .off)
        #expect(try await device.service.me()?.hasVerifiedPhone == false)
    }

    @Test func aNumberAlreadyConfirmedShowsOnAfterLoading() async throws {
        let (device, _) = try await deviceWithProfile()
        let phone = try #require(PhoneNumber("06 39 98 12 34"))
        try await device.service.sendPhoneCode(to: phone)
        _ = try await device.service.verifyPhone(phone, code: demoEmailCode)
        let (settings, _) = model(device)

        await settings.load()

        #expect(settings.numberStep == .on)
    }

    @Test func offlineTheNumberCannotBeConfirmed() async throws {
        let (device, _) = try await deviceWithProfile()
        let (settings, network) = model(device)
        network.isOffline = true

        await settings.sendNumberCode("06 39 98 12 34")

        #expect(settings.numberStep == .off)
        #expect(settings.message == offlineText)
    }
}
