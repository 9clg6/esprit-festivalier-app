import EFDomain
import Foundation
import Observation

/// « On peut me trouver par mon pseudo » (on by default) and « par mon numéro » (off by default, a separate
/// consent: my number, a 6-digit code, then on; removable). One model for E12 and E19 (FR-041, FR-042).
@MainActor @Observable
public final class FindabilityModel {
    public enum NumberStep: Equatable { case off, waitingForCode(PhoneNumber), on }

    private let service: any SocialService
    public private(set) var byPseudo = true
    public private(set) var numberStep = NumberStep.off
    /// The last number given was not a number.
    public private(set) var isNumberInvalid = false
    /// The offline text, or why the code was refused.
    public private(set) var message: String?

    public init(service: any SocialService) { self.service = service }

    public func load() async {
        guard let me = try? await service.me() else { return }
        byPseudo = me.findableByPseudo
        if me.hasVerifiedPhone { numberStep = .on } else if numberStep == .on { numberStep = .off }
    }

    /// On failure the switch goes back.
    public func setByPseudo(_ findable: Bool) async {
        do {
            byPseudo = try await service.setFindableByPseudo(findable).findableByPseudo
            message = nil
        } catch {
            byPseudo = !findable
            message = SocialMessage.text(for: error)
        }
    }

    public func sendNumberCode(_ text: String) async {
        guard let number = PhoneNumber(text) else {
            isNumberInvalid = true
            return
        }
        isNumberInvalid = false
        do {
            try await service.sendPhoneCode(to: number)
            numberStep = .waitingForCode(number)
            message = nil
        } catch {
            message = SocialMessage.text(for: error)
        }
    }

    public func confirm(code: String) async {
        guard case .waitingForCode(let number) = numberStep else { return }
        do {
            _ = try await service.verifyPhone(number, code: code)
            numberStep = .on
            message = nil
        } catch SocialError.wrongCode {
            message = "Ce code n'est pas bon. Vérifie les 6 chiffres."
        } catch {
            message = SocialMessage.text(for: error)
        }
    }

    public func cancelNumber() {
        guard case .waitingForCode = numberStep else { return }
        numberStep = .off
        isNumberInvalid = false
        message = nil
    }

    public func removeNumber() async {
        do {
            _ = try await service.removePhone()
            numberStep = .off
            message = nil
        } catch {
            message = SocialMessage.text(for: error)
        }
    }
}
