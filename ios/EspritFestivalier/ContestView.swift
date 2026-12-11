import EFDesign
import EFDomain
import SwiftUI

/// The contest screen: prize, end date and rules first, then « Participer » (STORY-046). Free: no price shown.
struct ContestView: View {
    @Environment(AccountModel.self) private var account
    @State private var model: ContestModel
    @State private var isSigningIn = false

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
        .navigationTitle("Jeu concours")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: account.session?.userId) { await model.load(session: account.session) }
        .sheet(isPresented: $isSigningIn) { SignInSheet() }
    }

    private func content(_ contest: Contest, festivalName: String) -> some View {
        let calendar = AppEnvironment.calendar
        let action = contest.action(
            session: account.session, participation: model.participation, now: appNow(), calendar: calendar)
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                prize(contest)
                VStack(alignment: .leading, spacing: 4) {
                    Text(contest.prizeTitle).efText(.title2).foregroundStyle(EFTextColor.ink.color)
                        .accessibilityIdentifier("contest.prize.title")
                    if !festivalName.isEmpty {
                        Text(festivalName).font(.subheadline).foregroundStyle(EFTextColor.ink2.color)
                    }
                    Text(contest.endText(calendar: calendar)).font(.subheadline.weight(.semibold))
                        .foregroundStyle(EFTextColor.accentDark.color)
                        .accessibilityIdentifier("contest.endDate")
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Règlement").efText(.title3).foregroundStyle(EFTextColor.ink.color)
                        .accessibilityAddTraits(.isHeader)
                    Text(contest.rules).font(.body).foregroundStyle(EFTextColor.ink.color)
                        .accessibilityIdentifier("contest.rules")
                }
                actionArea(contest, action: action, festivalName: festivalName, calendar: calendar)
                DemoCaption(text: "Données de démonstration : aucun lot n'est attribué.")
                    .accessibilityIdentifier("contest.demoCaption")
            }
            .padding(16)
        }
    }

    private func prize(_ contest: Contest) -> some View {
        Color(EFColorToken.thumb.color)
            .frame(height: 200)
            .overlay {
                AsyncImage(url: contest.prizeImageURL) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityHidden(true)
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

/// One plain row that opens a contest: on the festival sheet and on Home.
struct ContestRow: View {
    let contest: Contest
    let title: String
    let detail: String
    let identifier: String

    var body: some View {
        NavigationLink(value: Route.contest(contest.id)) {
            HStack(spacing: 12) {
                Image(systemName: "gift").font(.title3).foregroundStyle(EFTextColor.accentDark.color)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(EFTextColor.ink.color)
                    Text(detail).font(.footnote).foregroundStyle(EFTextColor.ink2.color)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").foregroundStyle(EFTextColor.muted.color).accessibilityHidden(true)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(EFColorToken.card.color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(detail)")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(identifier)
    }
}

/// One open contest on Home: the contest and its festival's name.
struct ContestRowData {
    let contest: Contest
    let festival: String

    /// The open contests whose festival is known, ending soonest first.
    static func load(_ environment: AppEnvironment) async -> [ContestRowData] {
        let open = ContestList.open(
            (try? await environment.contests.contests()) ?? [], now: appNow(), calendar: AppEnvironment.calendar)
        let festivals = (try? await environment.festivals.festivals(updatedSince: nil)) ?? []
        return open.compactMap { contest in
            festivals.first { $0.id == contest.festivalId }.map { ContestRowData(contest: contest, festival: $0.name) }
        }
    }
}

/// « Jeux concours » on Home: a row per open contest; nothing when none is open.
struct ContestsBlock: View {
    let rows: [ContestRowData]

    var body: some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Jeux concours").efText(.title2).foregroundStyle(EFTextColor.ink.color)
                    .accessibilityAddTraits(.isHeader)
                ForEach(rows, id: \.contest.id) { row in
                    ContestRow(
                        contest: row.contest, title: row.contest.prizeTitle,
                        detail: "\(row.festival) · \(row.contest.endText(calendar: AppEnvironment.calendar))",
                        identifier: "contest.row.\(row.contest.id)")
                }
                DemoCaption(text: "Données de démonstration : aucun lot n'est attribué.")
                    .accessibilityIdentifier("home.contests.demoCaption")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("home.contests")
        }
    }
}
