import Foundation
import Testing
import EFDomain
import EFData

// STORY-072, E22 « Mon profil » (UX, PRD FR-038, ADR-008 §3 rule 11 and §10).
// What the form shows and does, as a model in EFData (the app target has no unit tests; precedent SocialModel).
// Need: pseudo 3 to 20 chars of a-z 0-9 _ ., starts with a letter, ends with a letter or digit, unique without
// regard to case, reserved pseudos refused; display name 1 to 30 chars, the pseudo by default; « J'ai 15 ans ou
// plus » checked to create the profile (ADR-008 §10, no birth date); error under the field; the text on what
// friends see; « Créer mon profil » then « Enregistrer »; the pseudo goes lower case while typing and the « @ »
// is not typed.
// Assumed API (EFData):
//   @MainActor @Observable public final class ProfileFormModel {
//     public init(service: any SocialService, existing: MyProfile?)   // nil: creation
//     public var pseudoText: String          // lower-cased and stripped of "@" as it is set; prefilled when editing
//     public var displayName: String         // prefilled when editing
//     public var isOver15: Bool              // the checkbox, false at first
//     public let ageConfirmationLabel: String, pseudoHint: String, friendsSeeText: String
//     public var submitTitle: String         // "Créer mon profil" / "Enregistrer"
//     public var canSubmit: Bool             // pseudo typed, and (editing or checkbox ticked)
//     public private(set) var pseudoError: String?, displayNameError: String?, submitError: String?
//     public private(set) var savedProfile: MyProfile?
//     public func submit() async            // validates, saves through the service, fills the fields above
//   }
// Messages are the UX ones; the display-name message is not in the UX (open question), only its presence is specified.

private let formatMessage = "3 à 20 caractères : lettres, chiffres, _ et ."

@MainActor
private func creationForm(_ device: Device, ticked: Bool = true) -> ProfileFormModel {
    let form = ProfileFormModel(service: device.service, existing: nil)
    form.isOver15 = ticked
    return form
}

@MainActor
@Suite struct ProfileFormModelTests {
    // MARK: The texts

    @Test func theFormSaysWhatFriendsWillSee() async throws {
        let form = creationForm(try await signedInDevice())

        #expect(form.friendsSeeText == "Tes amis voient ton pseudo, ton nom et les festivals où tu vas. Personne d'autre.")
        #expect(form.pseudoHint == formatMessage)
        #expect(form.ageConfirmationLabel == "J'ai 15 ans ou plus")
    }

    @Test func creatingSaysCreateAndEditingSaysSave() async throws {
        let (device, me) = try await deviceWithProfile()

        #expect(creationForm(device).submitTitle == "Créer mon profil")
        #expect(ProfileFormModel(service: device.service, existing: me).submitTitle == "Enregistrer")
    }

    @Test func editingStartsFromTheCurrentProfile() async throws {
        let (device, me) = try await deviceWithProfile()

        let form = ProfileFormModel(service: device.service, existing: me)

        #expect(form.pseudoText == myPseudo)
        #expect(form.displayName == "Léa")
    }

    // MARK: Typing

    @Test func thePseudoGoesLowerCaseWhileTyping() async throws {
        let form = creationForm(try await signedInDevice())

        form.pseudoText = "Lea.Test"

        #expect(form.pseudoText == "lea.test")
    }

    @Test func theAtSignIsNotKept() async throws {
        let form = creationForm(try await signedInDevice())

        form.pseudoText = "@clem"

        #expect(form.pseudoText == "clem")
    }

    // MARK: 15 or older

    @Test func creatingNeedsTheFifteenOrOlderBox() async throws {
        let form = creationForm(try await signedInDevice(), ticked: false)
        form.pseudoText = "clem"

        #expect(!form.canSubmit)
        form.isOver15 = true
        #expect(form.canSubmit)
    }

    @Test func withoutTheBoxNothingIsSavedEvenIfSubmitIsCalled() async throws {
        let device = try await signedInDevice()
        let form = creationForm(device, ticked: false)
        form.pseudoText = "clem"

        await form.submit()

        #expect(form.savedProfile == nil)
        #expect(try await device.service.me() == nil)
    }

    @Test func editingDoesNotAskTheBoxAgain() async throws {
        let (device, me) = try await deviceWithProfile()

        let form = ProfileFormModel(service: device.service, existing: me)

        #expect(form.canSubmit)
    }

    @Test func nothingTypedCannotBeSubmitted() async throws {
        let form = creationForm(try await signedInDevice())

        #expect(!form.canSubmit)
    }

    // MARK: Pseudo rules

    @Test(arguments: [
        "ab", "abcdefghijklmnopqrstu", "1abc", "_abc", "abc_", "abc.", "léa", "a b c", "ab-cd", "emoji😀"
    ])
    func aMalformedPseudoIsExplainedUnderTheFieldAndNotSaved(text: String) async throws {
        let device = try await signedInDevice()
        let form = creationForm(device)
        form.pseudoText = text

        await form.submit()

        #expect(form.pseudoError == formatMessage)
        #expect(try await device.service.me() == nil)
    }

    @Test(arguments: ["abc", "a_1", "a.b", "abcdefghijklmnopqrst"])
    func theBoundariesOfAValidPseudoAreAccepted(text: String) async throws {
        let device = try await signedInDevice()
        let form = creationForm(device)
        form.pseudoText = text

        await form.submit()

        #expect(form.pseudoError == nil)
        #expect(form.savedProfile?.profile.pseudo.value == text)
    }

    @Test(arguments: ["admin", "Admin", "espritfestivalier", "moderation", "support"])
    func aReservedPseudoIsNotAvailable(text: String) async throws {
        let device = try await signedInDevice()
        let form = creationForm(device)
        form.pseudoText = text

        await form.submit()

        #expect(form.pseudoError == "Ce pseudo n'est pas disponible")
        #expect(try await device.service.me() == nil)
    }

    @Test(arguments: ["lea_rock", "LEA_ROCK"])
    func aTakenPseudoIsSaidTakenWhateverTheCase(text: String) async throws {
        let device = try await signedInDevice()
        let form = creationForm(device)
        form.pseudoText = text

        await form.submit()

        #expect(form.pseudoError == "Ce pseudo est déjà pris")
        #expect(try await device.service.me() == nil)
    }

    @Test func theErrorGoesAwayWhenThePseudoIsEdited() async throws {
        let form = creationForm(try await signedInDevice())
        form.pseudoText = "ab"
        await form.submit()
        #expect(form.pseudoError != nil)

        form.pseudoText = "abc"

        #expect(form.pseudoError == nil)
    }

    @Test func aRefusedPseudoCanBeFixedAndSaved() async throws {
        let device = try await signedInDevice()
        let form = creationForm(device)
        form.pseudoText = "admin"
        await form.submit()

        form.pseudoText = "clem"
        await form.submit()

        #expect(form.pseudoError == nil)
        #expect(form.savedProfile?.profile.pseudo.value == "clem")
    }

    // MARK: Display name

    @Test func theDisplayNameDefaultsToThePseudo() async throws {
        let form = creationForm(try await signedInDevice())
        form.pseudoText = "clem"
        form.displayName = ""

        await form.submit()

        #expect(form.savedProfile?.profile.displayName == "clem")
    }

    @Test func aBlankDisplayNameIsTheSameAsNone() async throws {
        let form = creationForm(try await signedInDevice())
        form.pseudoText = "clem"
        form.displayName = "   "

        await form.submit()

        #expect(form.savedProfile?.profile.displayName == "clem")
    }

    @Test func theDisplayNameIsTrimmed() async throws {
        let form = creationForm(try await signedInDevice())
        form.pseudoText = "clem"
        form.displayName = "  Clément  "

        await form.submit()

        #expect(form.savedProfile?.profile.displayName == "Clément")
    }

    @Test func thirtyCharactersAreEnough() async throws {
        let name = String(repeating: "é", count: 30)
        let form = creationForm(try await signedInDevice())
        form.pseudoText = "clem"
        form.displayName = name

        await form.submit()

        #expect(form.displayNameError == nil)
        #expect(form.savedProfile?.profile.displayName == name)
    }

    @Test func thirtyOneCharactersAreRefusedUnderTheNameFieldAndNothingIsSaved() async throws {
        let device = try await signedInDevice()
        let form = creationForm(device)
        form.pseudoText = "clem"
        form.displayName = String(repeating: "é", count: 31)

        await form.submit()

        #expect(form.displayNameError != nil)
        #expect(form.pseudoError == nil)
        #expect(try await device.service.me() == nil)
    }

    // MARK: Saving

    @Test func creatingTheProfileSavesItThroughTheService() async throws {
        let device = try await signedInDevice()
        let form = creationForm(device)
        form.pseudoText = "Clem"
        form.displayName = "Clément"

        await form.submit()

        let saved = try #require(try await device.service.me())
        #expect(saved.profile.pseudo.value == "clem")
        #expect(saved.profile.displayName == "Clément")
        #expect(form.savedProfile == saved)
        #expect(form.pseudoError == nil)
        #expect(form.submitError == nil)
    }

    @Test func changingThePseudoKeepsMyFriends() async throws {
        let (device, me) = try await deviceWithProfile()
        let before = try await device.service.friends().map(\.profile.id)
        let form = ProfileFormModel(service: device.service, existing: me)
        form.pseudoText = "lea.new"

        await form.submit()

        #expect(form.savedProfile?.profile.pseudo.value == "lea.new")
        #expect(try await device.service.friends().map(\.profile.id) == before)
    }

    @Test func keepingMyOwnPseudoWhileChangingTheNameIsNotAConflict() async throws {
        let (device, me) = try await deviceWithProfile()
        let form = ProfileFormModel(service: device.service, existing: me)
        form.displayName = "Léa M."

        await form.submit()

        #expect(form.pseudoError == nil)
        #expect(try await device.service.me()?.profile.displayName == "Léa M.")
    }

    // MARK: Offline

    @Test func offlineSaysSoAndSavesNothing() async throws {
        let device = try await signedInDevice()
        let (service, network) = switchable(device)
        network.isOffline = true
        let form = ProfileFormModel(service: service, existing: nil)
        form.isOver15 = true
        form.pseudoText = "clem"

        await form.submit()

        #expect(form.submitError == offlineMessage)
        #expect(form.pseudoError == nil)
        #expect(form.savedProfile == nil)
        network.isOffline = false
        #expect(try await device.service.me() == nil)
    }

    @Test func theOfflineMessageGoesAwayOnceTheSaveWorks() async throws {
        let device = try await signedInDevice()
        let (service, network) = switchable(device)
        network.isOffline = true
        let form = ProfileFormModel(service: service, existing: nil)
        form.isOver15 = true
        form.pseudoText = "clem"
        await form.submit()

        network.isOffline = false
        await form.submit()

        #expect(form.submitError == nil)
        #expect(form.savedProfile?.profile.pseudo.value == "clem")
    }
}
