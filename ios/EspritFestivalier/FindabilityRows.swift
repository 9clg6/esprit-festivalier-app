import EFData
import EFDomain
import EFDesign
import SwiftUI

/// « On peut me trouver par mon pseudo » and « par mon numéro » (STORY-073), the same rows in E12 and E19.
/// The number is a separate consent: my number, a 6-digit code, then on; it comes off at any time.
struct FindabilityRows: View {
    let model: FindabilityModel
    let isDemo: Bool
    @State private var isAsking = false
    @State private var number = ""
    @State private var code = ""

    var body: some View {
        Toggle("On peut me trouver par mon pseudo", isOn: Binding(
            get: { model.byPseudo }, set: { findable in Task { await model.setByPseudo(findable) } }))
            .tint(EFColorToken.accentFill.color)
        Toggle("On peut me trouver par mon numéro", isOn: Binding(get: { isOn }, set: { setNumber($0) }))
            .tint(EFColorToken.accentFill.color)
        numberRows
        if let message = model.message { note(message) }
    }

    @ViewBuilder private var numberRows: some View {
        switch model.numberStep {
        case .off: askRows
        case .waitingForCode(let phone): codeRows(phone)
        case .on: note("Ton numéro est confirmé. Tu peux le retirer à tout moment.")
        }
    }

    @ViewBuilder private var askRows: some View {
        if isAsking {
            field("Mon numéro", text: $number, keyboard: .phonePad)
            if model.isNumberInvalid { note("Ce numéro n'est pas valide. Exemple : 06 12 34 56 78.") }
            Button("Recevoir le code") { Task { await model.sendNumberCode(number) } }
                .disabled(number.isEmpty)
            Button("Annuler") { isAsking = false }
        } else {
            note("Ton numéro sert seulement à te trouver. Tu le confirmes avec un code.")
        }
    }

    @ViewBuilder private func codeRows(_ phone: PhoneNumber) -> some View {
        note("Un code à 6 chiffres est parti pour \(phone.value).")
        if isDemo { note("Démonstration : le code est \(MockAuthService.demoCode).") }
        field("Code à 6 chiffres", text: $code, keyboard: .numberPad)
        Button("Confirmer") { Task { await model.confirm(code: code) } }
            .disabled(code.isEmpty)
        Button("Annuler") { model.cancelNumber() }
    }

    private var isOn: Bool { model.numberStep != .off || isAsking }

    private func setNumber(_ on: Bool) {
        switch (on, model.numberStep) {
        case (true, .off): isAsking = true
        case (false, .on): Task { await model.removeNumber() }
        case (false, .waitingForCode): model.cancelNumber()
        default: break
        }
        if !on { isAsking = false }
    }

    private func field(_ title: String, text: Binding<String>, keyboard: UIKeyboardType) -> some View {
        TextField(title, text: text)
            .keyboardType(keyboard)
            .efText(.body)
            .frame(minHeight: 44)
    }

    private func note(_ text: String) -> some View {
        Text(text).efText(.bodySecondary).foregroundStyle(EFTextColor.ink2.color)
    }
}
