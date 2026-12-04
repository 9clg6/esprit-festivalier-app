import EFDomain
import Foundation
import Observation

/// E22 « Mon profil »: pseudo and display name, checked where they are typed (FR-038, ADR-008 §3 rule 11).
@MainActor @Observable
public final class ProfileFormModel {
    private let service: any SocialService
    private let existing: MyProfile?

    /// Lower case, and no « @ », as it is typed.
    public var pseudoText: String {
        didSet {
            let clean = pseudoText.lowercased().filter { $0 != "@" }
            if clean != pseudoText { pseudoText = clean }
            pseudoError = nil
        }
    }

    public var displayName: String { didSet { displayNameError = nil } }
    /// The checkbox of the creation (ADR-008 §10: no birth date).
    public var isOver15 = false
    public let ageConfirmationLabel = "J'ai 15 ans ou plus"
    public let pseudoHint = "3 à 20 caractères : lettres, chiffres, _ et ."
    public let friendsSeeText = "Tes amis voient ton pseudo, ton nom et les festivals où tu vas. Personne d'autre."
    public private(set) var pseudoError: String?
    public private(set) var displayNameError: String?
    public private(set) var submitError: String?
    public private(set) var savedProfile: MyProfile?

    /// `existing`: nil to create the profile.
    public init(service: any SocialService, existing: MyProfile?) {
        self.service = service
        self.existing = existing
        pseudoText = existing?.profile.pseudo.value ?? ""
        displayName = existing?.profile.displayName ?? ""
    }

    public var submitTitle: String { existing == nil ? "Créer mon profil" : "Enregistrer" }
    public var canSubmit: Bool { !pseudoText.isEmpty && (existing != nil || isOver15) }

    public func submit() async {
        guard canSubmit else { return }
        submitError = nil
        let pseudo = Pseudo(pseudoText)
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        pseudoError = pseudo == nil ? pseudoHint : nil
        displayNameError = name.count > 30 ? "30 caractères au plus" : nil
        guard let pseudo, displayNameError == nil else { return }
        do {
            let shown = name.isEmpty ? pseudo.value : name
            savedProfile = try await service.saveProfile(pseudo: pseudo, displayName: shown)
        } catch SocialError.pseudoTaken {
            pseudoError = "Ce pseudo est déjà pris"
        } catch SocialError.invalidPseudo {
            pseudoError = "Ce pseudo n'est pas disponible"
        } catch {
            submitError = SocialMessage.text(for: error)
        }
    }
}
