import EFDomain

/// What the social screens say when an action fails (UX "Social : états et hors ligne").
enum SocialMessage {
    static let offline = "Pas de réseau. Réessaie plus tard."
    static let demoCaption = "Données de démonstration : ces amis sont simulés."

    static func text(for error: Error) -> String {
        (error as? SocialError) == .offline ? offline : "Impossible pour l'instant, réessaie."
    }
}
