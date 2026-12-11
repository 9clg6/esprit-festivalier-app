import EFDesign
import EFDomain
import SwiftUI

/// The contest screen: prize photo, countdown, how to join, what you win, rules on demand (STORY-046). Free.
struct ContestView: View {
    @Environment(AccountModel.self) private var account
    @State private var model: ContestModel
    @State private var isSigningIn = false
    @State private var rulesAreOpen = false

    init(id: Contest.ID, environment: AppEnvironment) {
        _model = State(initialValue: ContestModel(
            id: id, source: environment.contests, store: environment.contestStore,
            festivals: environment.festivals))
    }

    var body: some View {
        Group {
            switch model.state {
            case .loading:
                ScrollView { SkeletonBlock(cornerRadius: 16).frame(height: 220).padding(16) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Chargement")
            case .failed:
                EmptyState(
                    systemImage: "wifi.exclamationmark", title: "Impossible de charger ce concours",
                    message: "Vérifie ta connexion, puis réessaie.", actionTitle: "Réessayer"
                ) { Task { await model.load(session: account.session) } }
                .frame(maxHeight: .infinity)
            case .loaded(let contest, let festivalName):
                content(contest, festivalName: festivalName)
            }
        }
        .background(EFColorToken.bg.color)
        // No title: it would sit on the photo.
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .task(id: account.session?.userId) { await model.load(session: account.session) }
        .sheet(isPresented: $isSigningIn) { SignInSheet() }
    }

    private func content(_ contest: Contest, festivalName: String) -> some View {
        let calendar = AppEnvironment.calendar
        let action = contest.action(
            session: account.session, participation: model.participation, now: appNow(), calendar: calendar)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(contest, festivalName: festivalName)
                VStack(alignment: .leading, spacing: 28) {
                    titleBlock(contest, festivalName: festivalName, calendar: calendar)
                    if !contest.prizeDetails.isEmpty {
                        Text(contest.prizeDetails).font(.body).foregroundStyle(EFTextColor.ink.color)
                            .accessibilityIdentifier("contest.prize.details")
                    }
                    actionArea(contest, action: action, festivalName: festivalName, calendar: calendar)
                    howTo(contest, calendar: calendar)
                    gains(contest)
                    Label(contest.drawText(calendar: calendar), systemImage: "calendar")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(EFTextColor.ink.color)
                        .accessibilityIdentifier("contest.drawDate")
                    rules(contest)
                    DemoCaption(text: "Données de démonstration : aucun lot n'est attribué.")
                        .accessibilityIdentifier("contest.demoCaption")
                }
                .padding(16)
            }
        }
        .ignoresSafeArea(edges: .top)
    }

    /// The prize photo, edge to edge under the status bar; the festival's name sits on it.
    private func header(_ contest: Contest, festivalName: String) -> some View {
        Color(EFColorToken.deep.color)
            .frame(maxWidth: .infinity).frame(height: 300)
            .overlay { AsyncImage(url: contest.prizeImageURL) { phase in
                if let image = phase.image { image.resizable().scaledToFill() }
            } }
            .overlay { HeroScrim(shadesBottom: true) }
            .overlay(alignment: .bottomLeading) {
                Text(festivalName).font(.subheadline.weight(.semibold)).foregroundStyle(EFTextColor.onFill.color)
                    .padding(16).accessibilityHidden(true)
            }
            .clipped()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(festivalName)
            .accessibilityIdentifier("contest.header")
    }

    private func titleBlock(_ contest: Contest, festivalName: String, calendar: Calendar) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Badge("Partenaire").accessibilityElement(children: .ignore).accessibilityLabel("Partenaire")
                .accessibilityIdentifier("contest.partner")
            Text(contest.prizeTitle).efText(.title2).foregroundStyle(EFTextColor.ink.color)
                .accessibilityIdentifier("contest.prize.title")
            if let countdown = contest.countdownText(now: appNow(), calendar: calendar) {
                Text(countdown).font(.subheadline.weight(.semibold)).foregroundStyle(EFTextColor.accentDark.color)
                    .accessibilityIdentifier("contest.countdown")
            }
            Text(contest.endText(calendar: calendar)).font(.subheadline).foregroundStyle(EFTextColor.ink2.color)
                .accessibilityIdentifier("contest.endDate")
        }
    }

    private func howTo(_ contest: Contest, calendar: Calendar) -> some View {
        let steps = [
            "Connecte-toi avec ton compte, gratuit.",
            "Appuie sur « Participer » : une participation par compte.",
            "\(contest.drawText(calendar: calendar)). Le gagnant est prévenu dans l'application."
        ]
        return VStack(alignment: .leading, spacing: 12) {
            Text("Comment participer").efText(.title3).foregroundStyle(EFTextColor.ink.color)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(index + 1)").font(.footnote.weight(.bold)).foregroundStyle(EFTextColor.onFill.color)
                        .frame(width: 24, height: 24).background(EFColorToken.accentFill.color, in: Circle())
                    Text(step).font(.body).foregroundStyle(EFTextColor.ink.color)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("contest.howTo.step.\(index + 1)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("contest.howTo")
    }

    @ViewBuilder
    private func gains(_ contest: Contest) -> some View {
        if !contest.gains.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Ce que tu gagnes").efText(.title3).foregroundStyle(EFTextColor.ink.color)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(contest.gains.enumerated()), id: \.offset) { index, gain in
                    Label(gain, systemImage: "gift").font(.body).foregroundStyle(EFTextColor.ink.color)
                        .accessibilityIdentifier("contest.gain.\(index)")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("contest.gains")
        }
    }

    private func rules(_ contest: Contest) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation { rulesAreOpen.toggle() } } label: {
                HStack {
                    Text("Lire le règlement").font(.subheadline.weight(.semibold))
                    Spacer(minLength: 8)
                    Image(systemName: rulesAreOpen ? "chevron.up" : "chevron.down").accessibilityHidden(true)
                }
                .foregroundStyle(EFTextColor.accentDark.color)
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(rulesAreOpen ? "Ouvert" : "Fermé")
            .accessibilityIdentifier("contest.rulesToggle")
            if rulesAreOpen {
                Text(contest.rules).font(.footnote).foregroundStyle(EFTextColor.ink2.color)
                    .accessibilityIdentifier("contest.rules")
            }
        }
    }

    @ViewBuilder
    private func actionArea(
        _ contest: Contest, action: ContestAction, festivalName: String, calendar: Calendar
    ) -> some View {
        switch action {
        case .participating:
            status(contest.participationText(calendar: calendar))
        case .ended:
            status("Concours terminé")
        case .signInToParticipate, .participate:
            VStack(alignment: .leading, spacing: 12) {
                Toggle(
                    "Recevoir les nouvelles " + (festivalName.isEmpty ? "du festival" : "de \(festivalName)"),
                    isOn: $model.festivalOptIn)
                    .font(.subheadline).foregroundStyle(EFTextColor.ink.color)
                    .accessibilityIdentifier("contest.optIn")
                Button { participate(action) } label: {
                    Text("Participer").font(.subheadline.weight(.semibold))
                        .foregroundStyle(EFTextColor.onFill.color)
                        .padding(.horizontal, 24).frame(minHeight: 44)
                        .background(EFColorToken.accentFill.color, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("contest.participate")
            }
        }
    }

    private func status(_ text: String) -> some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(EFTextColor.ink.color)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .padding(.horizontal, 12)
            .background(EFColorToken.card.color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityIdentifier("contest.status")
    }

    private func participate(_ action: ContestAction) {
        guard action == .participate, let session = account.session else {
            isSigningIn = true
            return
        }
        Task { await model.participate(session: session) }
    }
}
