/// The confirmations of E18, E19 and E20 (ADR-008 §3 rules 9 and 10). Neither person is told, and the
/// sentences do not guess a gender.
public struct SocialPrompt: Equatable, Sendable {
    public enum Kind: Sendable { case block, removeFriend, resetLink }

    public let kind: Kind
    public let title: String
    public let message: String

    public static func block(named name: String) -> SocialPrompt {
        SocialPrompt(
            kind: .block, title: "Bloquer \(name) ?",
            message: "Vous ne serez plus amis et cette personne ne pourra plus te trouver. "
                + "Elle ne sera pas prévenue.")
    }

    public static func removeFriend(named name: String) -> SocialPrompt {
        SocialPrompt(
            kind: .removeFriend, title: "Retirer \(name) de tes amis ?",
            message: "Cette personne ne sera pas prévenue.")
    }

    public static func resetLink() -> SocialPrompt {
        SocialPrompt(
            kind: .resetLink, title: "Réinitialiser ton lien ?",
            message: "Ton ancien lien et ton ancien QR code ne marcheront plus. Les amis que tu as déjà restent.")
    }
}

extension ReportReason {
    /// FR-046.
    public var title: String {
        switch self {
        case .name: "Pseudo ou nom déplacé"
        case .harassment: "Harcèlement"
        case .impersonation: "Usurpation d'identité"
        case .other: "Autre"
        }
    }
}
