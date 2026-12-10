import EFDesign
import EFDomain
import SwiftUI

/// The end of an article that cites a festival: the festival, then one row to its lineup, its sheet or the site
/// (TestFlight feedback 2026-12-10). A Maps place card: photo, name, dates, then icon, label and chevron.
struct ArticleFestivalCard: View {
    let ref: FestivalRef
    let environment: AppEnvironment
    /// The site page, through the article's own link handling.
    let openSite: (URL, String) -> Void
    @Environment(\.pushRoute) private var push
    /// Found once the card shows (never in `body`); the card appears with it.
    @State private var found: ArticleFestival.Destination?

    private static func festival(_ destination: ArticleFestival.Destination) -> Festival? {
        switch destination {
        case .lineup(let festival), .festival(let festival): festival
        case .site: nil
        }
    }

    private static func actionText(_ destination: ArticleFestival.Destination) -> (icon: String, label: String) {
        switch destination {
        case .lineup: ("music.note.list", "Voir la programmation")
        case .festival: ("calendar", "Voir le festival")
        case .site: ("safari", "Voir sur le site")
        }
    }

    var body: some View {
        Group {
            if let found { card(found) } else { Color.clear.frame(height: 1) }
        }
        .task {
            let data = try? await environment.lineupData()
            found = ArticleFestival.destination(
                for: ref, festivals: data?.festivals ?? [], lineups: data?.lineups ?? [])
        }
    }

    private func open(_ destination: ArticleFestival.Destination) {
        switch destination {
        case .lineup(let festival): push(.festivalLineup(festival.id))
        case .festival(let festival): push(.festival(festival.id))
        case .site:
            if let url = URL(string: "https://\(SiteLink.siteHost)/festival/\(ref.slug)/") { openSite(url, "") }
        }
    }

    private func card(_ destination: ArticleFestival.Destination) -> some View {
        let festival = Self.festival(destination)
        let text = Self.actionText(destination)
        return VStack(alignment: .leading, spacing: 0) {
            if let festival, festival.imageURL != nil { FestivalVisual(imageURL: festival.imageURL) }
            VStack(alignment: .leading, spacing: 2) {
                Text(festival?.name ?? ref.name).efText(.title2).foregroundStyle(EFTextColor.ink.color)
                if let festival {
                    Text("\(festival.whenText) · \(festival.city)").efText(.bodySecondary)
                        .foregroundStyle(EFTextColor.muted.color)
                }
            }
            .padding(16)
            Divider()
            Button { open(destination) } label: {
                HStack(spacing: 12) {
                    Image(systemName: text.icon).accessibilityHidden(true)
                    Text(text.label).efText(.strongLabel)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").accessibilityHidden(true)
                }
                .foregroundStyle(EFTextColor.accentDark.color)
                .padding(16)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(text.label)
            .accessibilityHint(festival?.name ?? ref.name)
        }
        .background(EFColorToken.sky.color, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}
