import Foundation
import Testing
import EFDomain
import EFData

// STORY-069, profile part. PRD FR-038 (pseudo rules, reserved pseudos, display name), FR-040 (friend
// code, reset), FR-041 (findable by pseudo), FR-042 (phone with the demo code), ADR-008 §5 (code `000000`,
// "mon code d'ami vient de mon userId"), rule 11.

@Suite struct MockSocialServiceProfileTests {
    // MARK: Creation

    @Test func creatingAProfileGivesMeMyPseudoNameAndAccount() async throws {
        let device = try await signedInDevice()

        let created = try await device.service.saveProfile(pseudo: try pseudo(myPseudo), displayName: "Léa")

        #expect(created.profile.pseudo.value == myPseudo)
        #expect(created.profile.displayName == "Léa")
        #expect(created.profile.id == (try await device.auth.session)?.userId)
        #expect(!created.friendCode.isEmpty)
        #expect(created.findableByPseudo)
        #expect(!created.hasVerifiedPhone)
        #expect(try await device.service.me() == created)
    }

    @Test func signedInWithoutAProfileMeIsNil() async throws {
        let device = try await signedInDevice()

        #expect(try await device.service.me() == nil)
    }

    @Test func theProfileIsStillThereAfterARelaunch() async throws {
        let (device, created) = try await deviceWithProfile()

        #expect(try await device.relaunched().service.me() == created)
    }

    @Test func aPseudoTypedWithCapitalsIsKeptInLowerCase() async throws {
        let device = try await signedInDevice()

        let created = try await device.service.saveProfile(pseudo: try pseudo("Lea.Demo"), displayName: "Léa")

        #expect(created.profile.pseudo.value == "lea.demo")
    }

    @Test func theProfileCanBeChangedWithoutBeingGivenTheScenarioAgain() async throws {
        let (device, created) = try await deviceWithProfile()
        let friendsBefore = try await device.service.friends().map(\.profile.id)

        let renamed = try await device.service.saveProfile(pseudo: try pseudo("lea.new"), displayName: "Léa B.")

        #expect(renamed.profile.id == created.profile.id)
        #expect(renamed.profile.pseudo.value == "lea.new")
        #expect(renamed.profile.displayName == "Léa B.")
        #expect(try await device.service.me() == renamed)
        #expect(try await device.service.friends().map(\.profile.id) == friendsBefore)
    }

    // MARK: Pseudo refused

    @Test func aPseudoTakenByASimulatedPersonIsRefused() async throws {
        let device = try await signedInDevice()
        let taken = try #require(try demoPeople().first).pseudo

        let error = await socialError { try await device.service.saveProfile(pseudo: try pseudo(taken), displayName: "X") }

        #expect(error == .pseudoTaken)
        #expect(try await device.service.me() == nil)
    }

    @Test func aPseudoIsTakenWhateverTheCase() async throws {
        let device = try await signedInDevice()
        let taken = try #require(try demoPeople().first).pseudo.uppercased()

        let error = await socialError { try await device.service.saveProfile(pseudo: try pseudo(taken), displayName: "X") }

        #expect(error == .pseudoTaken)
    }

    @Test(arguments: ["admin", "espritfestivalier", "moderation", "support"])
    func aReservedPseudoIsRefused(reserved: String) async throws {
        let device = try await signedInDevice()

        let error = await socialError { try await device.service.saveProfile(pseudo: try pseudo(reserved), displayName: "X") }

        #expect(error == .invalidPseudo)
    }

    @Test func keepingMyOwnPseudoWhenIChangeTheNameIsNotRefused() async throws {
        let (device, _) = try await deviceWithProfile()

        let renamed = try await device.service.saveProfile(pseudo: try pseudo(myPseudo), displayName: "Léa B.")

        #expect(renamed.profile.displayName == "Léa B.")
    }

    // MARK: Findable by pseudo

    @Test func beingFoundByPseudoCanBeSwitchedOffAndOn() async throws {
        let (device, _) = try await deviceWithProfile()

        let off = try await device.service.setFindableByPseudo(false)
        #expect(!off.findableByPseudo)
        #expect(try await device.service.me()?.findableByPseudo == false)

        let on = try await device.service.setFindableByPseudo(true)
        #expect(on.findableByPseudo)
    }

    @Test func theFindableSettingSurvivesARelaunch() async throws {
        let (device, _) = try await deviceWithProfile()
        _ = try await device.service.setFindableByPseudo(false)

        #expect(try await device.relaunched().service.me()?.findableByPseudo == false)
    }

    // MARK: Friend code

    @Test func theFriendCodeNeverShowsMyPseudoOrEmail() async throws {
        let (_, created) = try await deviceWithProfile()

        #expect(!created.friendCode.lowercased().contains("lea"))
        #expect(!created.friendCode.contains("@"))
    }

    @Test func theFriendCodeResolvesToMe() async throws {
        let (device, created) = try await deviceWithProfile()

        let person = try await device.service.person(code: created.friendCode)

        #expect(person.profile == created.profile)
        #expect(person.relation == .me)
    }

    @Test func theFriendCodeIsTheSameOnTwoDevicesForTheSameAccount() async throws {
        let (_, first) = try await deviceWithProfile()
        let (_, second) = try await deviceWithProfile()

        #expect(first.friendCode == second.friendCode)
    }

    @Test func resettingTheFriendCodeGivesANewOneAndTheOldOneStopsWorking() async throws {
        let (device, created) = try await deviceWithProfile()

        let reset = try await device.service.resetFriendCode()

        #expect(reset.friendCode != created.friendCode)
        #expect(try await device.service.me()?.friendCode == reset.friendCode)
        #expect(await socialError { try await device.service.person(code: created.friendCode) } == .unknownCode)
        #expect(try await device.service.person(code: reset.friendCode).relation == .me)
    }

    @Test func eachResetGivesADifferentCode() async throws {
        let (device, created) = try await deviceWithProfile()

        let second = try await device.service.resetFriendCode()
        let third = try await device.service.resetFriendCode()

        #expect(Set([created.friendCode, second.friendCode, third.friendCode]).count == 3)
    }

    // MARK: Phone

    @Test func aPhoneNumberConfirmedWithTheDemoCodeIsVerified() async throws {
        let (device, _) = try await deviceWithProfile()
        let phone = try #require(PhoneNumber("06 39 98 12 34"))

        try await device.service.sendPhoneCode(to: phone)
        let verified = try await device.service.verifyPhone(phone, code: demoEmailCode)

        #expect(verified.hasVerifiedPhone)
        #expect(try await device.service.me()?.hasVerifiedPhone == true)
    }

    @Test func aWrongCodeIsRefusedAndTheNumberStaysUnverified() async throws {
        let (device, _) = try await deviceWithProfile()
        let phone = try #require(PhoneNumber("06 39 98 12 34"))
        try await device.service.sendPhoneCode(to: phone)

        let error = await socialError { try await device.service.verifyPhone(phone, code: "123456") }

        #expect(error == .wrongCode)
        #expect(try await device.service.me()?.hasVerifiedPhone == false)
    }

    @Test func afterAWrongCodeTheRightOneStillWorks() async throws {
        let (device, _) = try await deviceWithProfile()
        let phone = try #require(PhoneNumber("06 39 98 12 34"))
        try await device.service.sendPhoneCode(to: phone)
        _ = await socialError { try await device.service.verifyPhone(phone, code: "123456") }

        #expect(try await device.service.verifyPhone(phone, code: demoEmailCode).hasVerifiedPhone)
    }

    @Test func theNumberCanBeRemovedAtAnyTime() async throws {
        let (device, _) = try await deviceWithProfile()
        let phone = try #require(PhoneNumber("06 39 98 12 34"))
        try await device.service.sendPhoneCode(to: phone)
        _ = try await device.service.verifyPhone(phone, code: demoEmailCode)

        let removed = try await device.service.removePhone()

        #expect(!removed.hasVerifiedPhone)
        #expect(try await device.service.me()?.hasVerifiedPhone == false)
    }
}
