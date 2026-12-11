import EFDesign
import EFDomain
import Observation
import SwiftUI

/// The contest as a card with the prize photo: the hero of Home and the card of the festival sheet (STORY-046).
/// The whole card opens the contest; the state pill is only a label.
struct ContestCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let contest: Contest
    let festival: String
    let isParticipating: Bool
    let minHeight: CGFloat
    let identifier: String

    private var calendar: Calendar { AppEnvironment.calendar }
    private var countdown: String { contest.countdownText(now: appNow(), calendar: calendar) ?? "Terminé" }
    private var state: String? {
        if isParticipating { return "Tu participes" }
        return contest.isOpen(at: appNow(), calendar: calendar) ? "Participer" : nil
    }

    var body: some View {
        NavigationLink(value: Route.contest(contest.id)) { card }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                ["Jeu concours partenaire", contest.prizeTitle, festival, countdown, state].compactMap { $0 }
                    .joined(separator: ", "))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(identifier)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Jeu concours").efText(.sectionHeader)
                Badge("Partenaire")
            }
            Text(contest.prizeTitle).efText(.title2).lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 3)
            Text("\(festival) · \(countdown)").font(.subheadline.weight(.semibold))
            if let state { statePill(state) }
        }
        .foregroundStyle(EFTextColor.onFill.color)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        // Same solid night panel as the article hero: white stays readable on any photo.
        .background(EFColorToken.night.color.opacity(0.85))
        .background(alignment: .top) {
            LinearGradient(
                colors: [EFColorToken.night.color.opacity(0), EFColorToken.night.color.opacity(0.85)],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: 72)
            .offset(y: -72)
        }
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .bottom)
        .background {
            EFColorToken.deep.color.overlay {
                AsyncImage(url: contest.prizeImageURL) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() }
                }
            }
            .clipped()
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func statePill(_ text: String) -> some View {
        HStack(spacing: 4) {
            if isParticipating { Image(systemName: "checkmark") }
            Text(text)
        }
        .font(.footnote.weight(.semibold))
        .padding(.horizontal, 14).frame(minHeight: 32)
        .background(isParticipating ? Color.white.opacity(0.2) : EFColorToken.accentFill.color, in: Capsule())
    }
}

/// The open contest that ends soonest, with its festival's name and whether this account joined.
struct ContestHeroData {
    let contest: Contest
    let festival: String
    let isParticipating: Bool

    /// Nil when no contest is open or its festival is unknown.
    static func load(_ environment: AppEnvironment, accountId: String?) async -> ContestHeroData? {
        let open = ContestList.open(
            (try? await environment.contests.contests()) ?? [], now: appNow(), calendar: AppEnvironment.calendar)
        let festivals = (try? await environment.festivals.festivals(updatedSince: nil)) ?? []
        for contest in open {
            guard let festival = festivals.first(where: { $0.id == contest.festivalId }) else { continue }
            var joined = false
            if let accountId {
                let stored = await environment.contestStore.participation(contestId: contest.id, accountId: accountId)
                joined = stored != nil
            }
            return ContestHeroData(contest: contest, festival: festival.name, isParticipating: joined)
        }
        return nil
    }
}

/// The data of the Home hero. Its own observable, so the hero redraws when it arrives even if the feed does not.
@MainActor @Observable
final class ContestHeroModel {
    private(set) var data: ContestHeroData?

    func reload(_ environment: AppEnvironment, accountId: String?) async {
        let loaded = await ContestHeroData.load(environment, accountId: accountId)
        // A cancelled run (the account changed meanwhile) must not blank the hero.
        if !Task.isCancelled { data = loaded }
    }
}

/// The first block of Home: the hero of the open contest that ends soonest, nothing when none is open.
struct ContestHero: View {
    let model: ContestHeroModel

    var body: some View {
        if let data = model.data {
            VStack(alignment: .leading, spacing: 8) {
                ContestCard(
                    contest: data.contest, festival: data.festival, isParticipating: data.isParticipating,
                    minHeight: 280, identifier: "home.contestHero")
                DemoCaption(text: "Données de démonstration : aucun lot n'est attribué.")
                    .accessibilityIdentifier("home.contests.demoCaption")
            }
        }
    }
}
